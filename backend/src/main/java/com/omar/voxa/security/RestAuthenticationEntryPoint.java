package com.omar.voxa.security;

import com.omar.voxa.common.error.AuthChallenge;
import com.omar.voxa.common.error.ErrorCode;
import com.omar.voxa.common.error.TokenKind;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import java.io.IOException;
import org.springframework.http.HttpHeaders;
import org.springframework.security.core.AuthenticationException;
import org.springframework.security.web.AuthenticationEntryPoint;

/**
 * 401 for a protected endpoint without a usable access token: UNAUTHORIZED when no token was sent, otherwise
 * the TOKEN_EXPIRED / TOKEN_INVALID recorded by {@link JwtAuthenticationFilter}. The app refreshes only on
 * TOKEN_EXPIRED (read from the body {@code code}); the header follows RFC 6750.
 */
public class RestAuthenticationEntryPoint implements AuthenticationEntryPoint {

    private final SecurityErrorWriter writer;

    public RestAuthenticationEntryPoint(SecurityErrorWriter writer) {
        this.writer = writer;
    }

    @Override
    public void commence(HttpServletRequest request, HttpServletResponse response,
                         AuthenticationException authException) throws IOException {
        ErrorCode code = request.getAttribute(JwtAuthenticationFilter.AUTH_ERROR_ATTRIBUTE) instanceof ErrorCode recorded
                ? recorded
                : ErrorCode.UNAUTHORIZED;
        String description = switch (code) {
            case TOKEN_EXPIRED -> TokenKind.ACCESS.expiredDescription();
            case TOKEN_INVALID -> TokenKind.ACCESS.invalidDescription();
            default -> null;
        };
        response.setHeader(HttpHeaders.WWW_AUTHENTICATE, AuthChallenge.header(code, description));
        writer.write(response, code);
    }
}
