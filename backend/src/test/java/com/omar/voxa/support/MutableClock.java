package com.omar.voxa.support;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneId;
import java.time.ZoneOffset;

/** A UTC clock tests move by hand (lock expiry, the UTC day boundary): no sleeping. */
public final class MutableClock extends Clock {

    private volatile Instant now;
    private final boolean ticking;

    /** A clock that stands still until moved. */
    public MutableClock(Instant start) {
        this(start, false);
    }

    /**
     * @param ticking each read moves it on by one microsecond, so rows written one after another keep their order
     *                (whole-second values such as Retry-After are unchanged: they round up)
     */
    public MutableClock(Instant start, boolean ticking) {
        this.now = start;
        this.ticking = ticking;
    }

    public synchronized void set(Instant instant) {
        now = instant;
    }

    public synchronized void advance(Duration duration) {
        now = now.plus(duration);
    }

    @Override
    public ZoneId getZone() {
        return ZoneOffset.UTC;
    }

    @Override
    public Clock withZone(ZoneId zone) {
        return this;
    }

    @Override
    public synchronized Instant instant() {
        Instant current = now;
        if (ticking) {
            now = current.plusNanos(1_000);
        }
        return current;
    }
}
