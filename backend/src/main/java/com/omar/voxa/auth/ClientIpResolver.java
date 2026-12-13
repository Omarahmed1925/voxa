package com.omar.voxa.auth;

import io.netty.util.NetUtil;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

/**
 * The client address for per-IP throttling (spec 008 AC11). By default the socket peer ({@code remoteAddr}): any
 * {@code X-Forwarded-For} a client sends is ignored, so it can neither dodge nor poison the limits. Behind a reverse
 * proxy that sets a header, name it in {@code voxa.auth.trusted-proxy-header} (e.g. {@code X-Real-IP}); its right-most
 * value is used (the one the trusted proxy added), and {@code remoteAddr} when it is missing, blank or not a plain IP
 * literal ({@code ip:port}, {@code [v6]}, a zone id, "unknown", anything else): such values would otherwise each become
 * their own throttling source. Only set it when every request reaches the app through that proxy.
 */
@Component
public class ClientIpResolver {

    private final String trustedHeader;

    public ClientIpResolver(@Value("${voxa.auth.trusted-proxy-header:}") String trustedHeader) {
        this.trustedHeader = trustedHeader == null ? "" : trustedHeader.strip();
    }

    public String resolve(HttpServletRequest request) {
        if (!trustedHeader.isEmpty()) {
            String value = request.getHeader(trustedHeader);
            if (value != null) {
                int comma = value.lastIndexOf(',');
                String last = (comma < 0 ? value : value.substring(comma + 1)).strip();
                if (isIpLiteral(last)) {
                    return last;
                }
            }
        }
        return request.getRemoteAddr();
    }

    /** A plain IPv4 or IPv6 address, checked as text only (never a DNS lookup). */
    static boolean isIpLiteral(String value) {
        if (value.isEmpty() || value.length() > 45) {
            return false;
        }
        if (NetUtil.isValidIpV4Address(value)) {
            return true;
        }
        return value.indexOf('[') < 0 && value.indexOf('%') < 0 && NetUtil.isValidIpV6Address(value);
    }
}
