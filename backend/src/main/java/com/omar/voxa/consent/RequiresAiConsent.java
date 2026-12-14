package com.omar.voxa.consent;

import java.lang.annotation.Documented;
import java.lang.annotation.ElementType;
import java.lang.annotation.Retention;
import java.lang.annotation.RetentionPolicy;
import java.lang.annotation.Target;

/**
 * Marks a controller method that sends user content to the AI provider. {@link AiConsentInterceptor} answers 403
 * AI_CONSENT_REQUIRED before the method runs (before validation, ownership and any AI call) when the signed-in user
 * has not agreed to the current consent version. {@code AiConsentGateIntegrationTest} pins the set of marked routes.
 */
@Documented
@Target(ElementType.METHOD)
@Retention(RetentionPolicy.RUNTIME)
public @interface RequiresAiConsent {

    /** The OpenAPI description of the 403 every marked route can answer. */
    String DOC_403 = "AI_CONSENT_REQUIRED: the user has not agreed that their content is sent to Google Gemini "
            + "(checked first, before validation and ownership; no AI call is made). Agree with POST "
            + "/api/v1/me/ai-consent";
}
