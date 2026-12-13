package com.omar.voxa.auth;

import com.omar.voxa.common.error.RateLimitedException;
import java.net.Inet4Address;
import java.net.Inet6Address;
import java.net.InetAddress;
import java.net.UnknownHostException;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.HexFormat;
import java.util.Iterator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.regex.Pattern;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

/**
 * Per-client-address limit on login and register attempts (spec 008 AC9, AC11), in memory, as <b>defence in depth</b>:
 * the per-email lockout in Postgres is the real protection. Fixed windows of {@code ipWindow}.
 * <ul>
 *   <li>IPv4, and IPv6 forms that carry an IPv4 address (IPv4-mapped {@code ::ffff:0:0/96}, IPv4-compatible
 *       {@code ::/96}, NAT64 {@code 64:ff9b::/96}), count on that IPv4 address: one client, one bucket.</li>
 *   <li>Other IPv6 addresses count per /48 ({@code ip48MaxAttempts}, checked first: a refusing /48 creates or counts
 *       nothing else) and per /64 ({@code ipMaxAttempts}). One /48 holds at most {@link #MAX_64_PER_48} /64 windows;
 *       beyond that its new /64s count only on the /48, so one allocation cannot fill the map.</li>
 *   <li>Never refuses an address it has no record for. Bounded to {@code maxKeys} windows: when full, expired windows
 *       go first, then the window with the fewest attempts that is under its limit (ties: the oldest), and if every
 *       window is at its limit, the oldest one (a warning, at most once per window). Losing a window only weakens the
 *       per-address limit for that address; it never unlocks an email.</li>
 * </ul>
 * Addresses are parsed with {@link InetAddress} only when they are literals (so never a DNS lookup); anything else
 * counts as its own key. Logs never carry the address.
 */
final class IpRateLimiter {

    /** Most /64 windows one /48 may hold at once. */
    static final int MAX_64_PER_48 = 64;

    private static final Logger log = LoggerFactory.getLogger(IpRateLimiter.class);
    private static final Pattern IPV4 = Pattern.compile("\\d{1,3}(\\.\\d{1,3}){3}");
    private static final Pattern IPV6_LITERAL = Pattern.compile("\\[?[0-9A-Fa-f:.]*:[0-9A-Fa-f:.]*(%[\\w.-]+)?]?");
    private static final byte[] NAT64_PREFIX = {0, 0x64, (byte) 0xff, (byte) 0x9b, 0, 0, 0, 0, 0, 0, 0, 0};

    private static final class Window {
        final Instant end;
        final int limit;
        /** The /48 key of a /64 window, else {@code null}. */
        final String parent;
        int attempts;

        Window(Instant end, int limit, String parent) {
            this.end = end;
            this.limit = limit;
            this.parent = parent;
        }

        boolean full() {
            return attempts >= limit;
        }
    }

    /** One bucket an attempt counts in; {@code parent} is the /48 key of a /64 bucket. */
    record Bucket(String key, int limit, String parent) {

        Bucket(String key, int limit) {
            this(key, limit, null);
        }
    }

    private final AuthRateLimitProperties properties;
    private final Clock clock;
    /** The shortest gap between two expiry passes triggered by a full map. */
    static final Duration PURGE_INTERVAL = Duration.ofSeconds(1);

    private Instant nextPurge = Instant.MIN;
    private final LinkedHashMap<String, Window> windows = new LinkedHashMap<>();
    private final Map<String, Integer> childrenOf48 = new HashMap<>();
    private Instant evictWarnedUntil = Instant.MIN;

    IpRateLimiter(AuthRateLimitProperties properties, Clock clock) {
        this.properties = properties;
        this.clock = clock;
    }

    /** @throws RateLimitedException a bucket of {@code ip} used up its attempts in this window */
    synchronized void attempt(String ip) {
        Instant now = clock.instant();
        List<Bucket> buckets = buckets(ip, properties.ipMaxAttempts(), properties.ip48MaxAttempts());
        // The coarse bucket first: a /48 that already refuses creates or counts nothing else.
        Window first = live(buckets.get(0).key(), now);
        if (first != null && first.full() && buckets.size() > 1) {
            log.info("Auth attempt throttled: too many attempts from one address");
            throw new RateLimitedException(Duration.between(now, first.end));
        }
        List<Window> counted = new ArrayList<>();
        List<String> keys = new ArrayList<>();
        for (Bucket bucket : buckets) {
            Window window = live(bucket.key(), now);
            if (window == null) {
                if (bucket.parent() != null
                        && childrenOf48.getOrDefault(bucket.parent(), 0) >= MAX_64_PER_48) {
                    continue; // this /48 holds enough /64s: count on the /48 only
                }
                makeRoom(now, keys);
                window = new Window(now.plus(properties.ipWindow()), bucket.limit(), bucket.parent());
                windows.put(bucket.key(), window);
                if (bucket.parent() != null) {
                    childrenOf48.merge(bucket.parent(), 1, Integer::sum);
                }
            }
            counted.add(window);
            keys.add(bucket.key());
        }
        Window over = null;
        for (Window window : counted) {
            window.attempts++;
            if (window.attempts > window.limit && (over == null || window.end.isAfter(over.end))) {
                over = window;
            }
        }
        if (over != null) {
            log.info("Auth attempt throttled: too many attempts from one address");
            throw new RateLimitedException(Duration.between(now, over.end));
        }
    }

    /** The live window of {@code key}, or {@code null} (an expired one is dropped). */
    private Window live(String key, Instant now) {
        Window window = windows.get(key);
        if (window != null && !window.end.isAfter(now)) {
            drop(key);
            return null;
        }
        return window;
    }

    /**
     * Frees one slot when full. Never refuses: expired windows first, then the fewest attempts under the limit (ties:
     * the oldest), else the oldest window even at its limit. Never one in {@code keep} (this attempt's).
     */
    private void makeRoom(Instant now, List<String> keep) {
        if (windows.size() < properties.maxKeys()) {
            return;
        }
        // At most one full expiry pass per second here (performance review): a flood of new addresses at the cap
        // would otherwise scan the map on every attempt. The scheduled purge clears expired windows too.
        if (!now.isBefore(nextPurge)) {
            nextPurge = now.plus(PURGE_INTERVAL);
            purge(now);
            if (windows.size() < properties.maxKeys()) {
                return;
            }
        }
        String victim = null;
        String oldest = null;
        int fewest = Integer.MAX_VALUE;
        // Insertion order is creation order: the first of equal counts is the oldest.
        for (Map.Entry<String, Window> entry : windows.entrySet()) {
            if (keep.contains(entry.getKey())) {
                continue;
            }
            Window window = entry.getValue();
            if (!window.end.isAfter(now)) {
                // An expired window is always the victim: never evict a live one while one exists (the full expiry
                // pass above runs at most once per PURGE_INTERVAL).
                victim = entry.getKey();
                break;
            }
            if (oldest == null) {
                oldest = entry.getKey();
            }
            if (!window.full() && window.attempts < fewest) {
                fewest = window.attempts;
                victim = entry.getKey();
            }
        }
        if (victim == null) {
            victim = oldest;
            if (now.isAfter(evictWarnedUntil)) {
                evictWarnedUntil = now.plus(properties.ipWindow());
                log.warn("Auth address limit full: a window at its limit was dropped to admit a new address");
            }
        }
        if (victim != null) {
            drop(victim);
        }
    }

    /** Removes every expired window (the scheduled cleanup of {@link LoginThrottle}). */
    synchronized int purgeExpired(Instant now) {
        return purge(now);
    }

    private int purge(Instant now) {
        int removed = 0;
        for (Iterator<Map.Entry<String, Window>> it = windows.entrySet().iterator(); it.hasNext(); ) {
            Map.Entry<String, Window> entry = it.next();
            if (!entry.getValue().end.isAfter(now)) {
                it.remove();
                forgetChild(entry.getValue());
                removed++;
            }
        }
        return removed;
    }

    private void drop(String key) {
        Window window = windows.remove(key);
        if (window != null) {
            forgetChild(window);
        }
    }

    private void forgetChild(Window window) {
        if (window.parent != null) {
            childrenOf48.computeIfPresent(window.parent, (k, n) -> n <= 1 ? null : n - 1);
        }
    }

    synchronized int trackedWindows() {
        return windows.size();
    }

    /**
     * The buckets an attempt from {@code ip} counts in, coarse first: {@code v4:a.b.c.d}; or {@code v6/48:…} then
     * {@code v6/64:…}; or the raw value when it is not an address literal.
     */
    static List<Bucket> buckets(String ip, int perAddress, int per48) {
        InetAddress address = parse(ip);
        if (address instanceof Inet4Address v4) {
            return List.of(new Bucket("v4:" + v4.getHostAddress(), perAddress));
        }
        if (address instanceof Inet6Address v6) {
            byte[] bytes = v6.getAddress();
            byte[] embedded = embeddedIpv4(bytes);
            if (embedded != null) {
                try {
                    return List.of(new Bucket("v4:" + InetAddress.getByAddress(embedded).getHostAddress(), perAddress));
                } catch (UnknownHostException e) {
                    throw new IllegalStateException(e); // 4 bytes is always valid
                }
            }
            HexFormat hex = HexFormat.of();
            String key48 = "v6/48:" + hex.formatHex(bytes, 0, 6);
            return List.of(new Bucket(key48, per48), new Bucket("v6/64:" + hex.formatHex(bytes, 0, 8), perAddress,
                    key48));
        }
        return List.of(new Bucket("raw:" + ip, perAddress));
    }

    /**
     * The finest bucket of {@code ip}: the client source the per-(email, source) lockout counts on ({@code v4:…}, an
     * IPv6 {@code v6/64:…}, or {@code raw:…}). An IPv4 address inside IPv6 is the same source as that IPv4 address.
     */
    static String sourceKey(String ip) {
        List<Bucket> buckets = buckets(ip, 1, 1);
        return buckets.get(buckets.size() - 1).key();
    }

    /**
     * The client network of {@code ip} for the per-email ceiling and the per-network limit: an IPv4 /24
     * ({@code v4/24:a.b.c}), an IPv6 /48 ({@code v6/48:…}), or {@code raw:…}. An IPv4 address inside IPv6 is in that
     * IPv4 address's /24.
     */
    static String networkKey(String ip) {
        String first = buckets(ip, 1, 1).get(0).key();
        if (first.startsWith("v4:")) {
            return "v4/24:" + first.substring(3, first.lastIndexOf('.'));
        }
        return first;
    }

    /** The IPv4 address inside an IPv4-compatible or NAT64 IPv6 address, else {@code null}. */
    private static byte[] embeddedIpv4(byte[] bytes) {
        boolean compatible = true;
        boolean nat64 = true;
        for (int i = 0; i < 12; i++) {
            compatible &= bytes[i] == 0;
            nat64 &= bytes[i] == NAT64_PREFIX[i];
        }
        // ::/96 holds :: and ::1 too; those are not IPv4 clients.
        if ((compatible && bytes[12] != 0) || nat64) {
            return new byte[] {bytes[12], bytes[13], bytes[14], bytes[15]};
        }
        return null;
    }

    /** An address literal, parsed without any lookup; {@code null} for anything else. */
    private static InetAddress parse(String ip) {
        if (ip == null || ip.isEmpty()) {
            return null;
        }
        boolean v4 = IPV4.matcher(ip).matches();
        if (!v4 && !IPV6_LITERAL.matcher(ip).matches()) {
            return null;
        }
        if (v4) {
            for (String part : ip.split("\\.")) {
                if (Integer.parseInt(part) > 255) {
                    return null;
                }
            }
        }
        try {
            // A dotted quad or a string with ':' is parsed as a literal (or rejected); never resolved via DNS.
            return InetAddress.getByName(ip);
        } catch (UnknownHostException | IllegalArgumentException e) {
            return null;
        }
    }
}
