package com.omar.voxa.auth;

import jakarta.servlet.http.HttpServletRequest;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

/**
 * The client address for per-IP throttling (spec 008 AC11). By default the socket peer ({@code remoteAddr}): any
 * {@code X-Forwarded-For} a client sends is ignored, so it can neither dodge nor poison the limits. Behind a reverse
 * proxy that sets a header, name it in {@code voxa.auth.trusted-proxy-header} (e.g. {@code X-Real-IP}); its right-most
 * value is used (the one the trusted proxy added), and {@code remoteAddr} when it is missing or blank. Only set it when
 * every request reaches the app through that proxy.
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
                if (!last.isEmpty() && last.length() <= 64) {
                    return last;
                }
            }
        }
        return request.getRemoteAddr();
    }
}
