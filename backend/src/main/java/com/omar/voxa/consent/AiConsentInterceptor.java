package com.omar.voxa.consent;

import com.omar.voxa.security.AuthenticatedUser;
import com.omar.voxa.user.AiConsentService;
import com.omar.voxa.common.error.AiConsentRequiredException;
import jakarta.servlet.DispatcherType;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.stereotype.Component;
import org.springframework.web.method.HandlerMethod;
import org.springframework.web.servlet.HandlerInterceptor;

/**
 * The one consent gate of every {@link RequiresAiConsent} route (spec 010 AC7): runs after the security filters (so the
 * principal is known) and before argument binding. The thrown {@link com.omar.voxa.common.error.ApiException} becomes
 * the usual JSON error through {@code GlobalExceptionHandler}.
 */
@Component
public class AiConsentInterceptor implements HandlerInterceptor {

    private final AiConsentService consentService;

    public AiConsentInterceptor(AiConsentService consentService) {
        this.consentService = consentService;
    }

    @Override
    public boolean preHandle(HttpServletRequest request, HttpServletResponse response, Object handler) {
        // The async dispatch that completes a stream was already checked on the request that started it.
        if (request.getDispatcherType() == DispatcherType.ASYNC
                || !(handler instanceof HandlerMethod method && method.hasMethodAnnotation(RequiresAiConsent.class))) {
            return true;
        }
        Authentication authentication = SecurityContextHolder.getContext().getAuthentication();
        if (authentication == null || !(authentication.getPrincipal() instanceof AuthenticatedUser user)) {
            // Cannot happen (every AI route needs a token, so Spring Security answered 401 first); fail closed.
            throw new AiConsentRequiredException();
        }
        consentService.require(user.id());
        return true;
    }
}
