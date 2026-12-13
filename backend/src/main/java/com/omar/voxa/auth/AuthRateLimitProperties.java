package com.omar.voxa.auth;

import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotNull;
import java.time.Duration;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.boot.context.properties.bind.DefaultValue;
import org.springframework.validation.annotation.Validated;

/**
 * {@code voxa.auth.rate-limit.*} (spec 008 AC9-AC11). The per-email lockout lives in Postgres ({@code login_failures});
 * the per-address limit is in memory, per instance (Voxa runs on one node).
 *
 * @param maxFailures   failed logins (or account-deletion passwords) of one normalized email from one client source
 *                      (an IPv4 address or an IPv6 /64) within {@code failureWindow} that lock that pair
 * @param emailMaxNetworks distinct client networks (IPv4 /24, IPv6 /48) whose failed attempts at one email within
 *                      {@code failureWindow} lock the email for every source except known-good ones (stops
 *                      distributed guessing; one network alone never reaches it)
 * @param networkMaxFailures failed attempts at one email from one client network within {@code failureWindow} that
 *                      lock that (email, network) pair; at least {@code maxFailures}
 * @param emailMaxFailures failed attempts at one email from all sources together within {@code failureWindow} (every
 *                      attempt counts) that lock the email for every source except known-good ones; at least
 *                      {@code maxFailures}
 * @param failureWindow how far back failures count
 * @param lockDuration  how long a locked email answers 429 RATE_LIMITED, even with the right password
 * @param ipMaxAttempts login and register attempts from one client address (an IPv4 address, or an IPv6 /64) within
 *                      {@code ipWindow}, across all emails
 * @param ipWindow      the fixed window of the per-IP count
 * @param maxKeys       most address windows held in memory; when full, the window with the fewest attempts (never
 *                      one at its limit) makes room
 * @param ip48MaxAttempts attempts from one IPv6 /48 within {@code ipWindow} (all its /64s together)
 */
@Validated
@ConfigurationProperties("voxa.auth.rate-limit")
public record AuthRateLimitProperties(
        @DefaultValue("5") @Min(1) @Max(1000) int maxFailures,
        @DefaultValue("PT15M") @NotNull Duration failureWindow,
        @DefaultValue("PT15M") @NotNull Duration lockDuration,
        @DefaultValue("20") @Min(1) @Max(100_000) int ipMaxAttempts,
        @DefaultValue("PT15M") @NotNull Duration ipWindow,
        @DefaultValue("10000") @Min(10) @Max(10_000_000) int maxKeys,
        @DefaultValue("100") @Min(1) @Max(10_000_000) int ip48MaxAttempts,
        @DefaultValue("4") @Min(2) @Max(10_000) int emailMaxNetworks,
        @DefaultValue("10") @Min(1) @Max(100_000) int networkMaxFailures,
        @DefaultValue("20") @Min(1) @Max(100_000) int emailMaxFailures) {

    public AuthRateLimitProperties {
        if (networkMaxFailures < maxFailures) {
            throw new IllegalArgumentException(
                    "voxa.auth.rate-limit.network-max-failures must be at least max-failures");
        }
        if (emailMaxFailures < maxFailures) {
            throw new IllegalArgumentException("voxa.auth.rate-limit.email-max-failures must be at least max-failures");
        }
    }
}
