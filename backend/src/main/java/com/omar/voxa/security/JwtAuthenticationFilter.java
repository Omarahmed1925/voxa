package com.omar.voxa.security;

import com.omar.voxa.common.error.ErrorCode;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import java.io.IOException;
import java.util.List;
import org.springframework.http.HttpHeaders;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.context.SecurityContext;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.core.context.SecurityContextHolderStrategy;
import org.springframework.web.filter.OncePerRequestFilter;

/**
 * Reads {@code Authorization: Bearer <jwt>}. A valid token authenticates the request. A missing, expired or
 * invalid token never fails the request here: the problem is recorded in a request attribute and the chain
 * continues, so public endpoints still work, and {@link RestAuthenticationEntryPoint} reports it only when
 * the endpoint needs authentication. This filter never writes a response.
 *
 * <p>Instantiated inside {@code SecurityConfig} (not a bean), so Boot does not also register it as a servlet filter.
 */
public class JwtAuthenticationFilter extends OncePerRequestFilter {

    /** Holds the {@link ErrorCode} (TOKEN_EXPIRED or TOKEN_INVALID) of a rejected token. */
    public static final String AUTH_ERROR_ATTRIBUTE = "voxa.auth.error";
    private static final String BEARER_PREFIX = "Bearer ";

    private final JwtService jwtService;
    private final ActiveUserCheck activeUserCheck;
    private final SecurityContextHolderStrategy contextHolder = SecurityContextHolder.getContextHolderStrategy();

    public JwtAuthenticationFilter(JwtService jwtService, ActiveUserCheck activeUserCheck) {
        this.jwtService = jwtService;
        this.activeUserCheck = activeUserCheck;
    }

    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
            throws ServletException, IOException {
        String header = request.getHeader(HttpHeaders.AUTHORIZATION);
        if (header != null) {
            authenticate(header, request);
        }
        chain.doFilter(request, response);
    }

    private void authenticate(String header, HttpServletRequest request) {
        if (!header.regionMatches(true, 0, BEARER_PREFIX, 0, BEARER_PREFIX.length())) {
            reject(request, ErrorCode.TOKEN_INVALID); // e.g. "Basic ..."
            return;
        }
        String token = header.substring(BEARER_PREFIX.length()).strip();
        switch (jwtService.parse(token)) {
            case AccessTokenResult.Valid valid when !activeUserCheck.isActive(valid.userId()) ->
                    // Signed before the account was deleted: the same 401 as any invalid token (spec 008 AC22).
                    reject(request, ErrorCode.TOKEN_INVALID);
            case AccessTokenResult.Valid valid -> {
                var authentication = UsernamePasswordAuthenticationToken.authenticated(
                        new AuthenticatedUser(valid.userId()), null, List.of());
                SecurityContext context = contextHolder.createEmptyContext();
                context.setAuthentication(authentication);
                contextHolder.setContext(context);
            }
            case AccessTokenResult.Expired expired -> reject(request, ErrorCode.TOKEN_EXPIRED);
            case AccessTokenResult.Invalid invalid -> reject(request, ErrorCode.TOKEN_INVALID);
        }
    }

    private void reject(HttpServletRequest request, ErrorCode code) {
        contextHolder.clearContext();
        request.setAttribute(AUTH_ERROR_ATTRIBUTE, code);
    }
}
