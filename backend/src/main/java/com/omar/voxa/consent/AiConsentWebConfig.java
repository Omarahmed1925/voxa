package com.omar.voxa.consent;

import org.springframework.context.annotation.Configuration;
import org.springframework.web.servlet.config.annotation.InterceptorRegistry;
import org.springframework.web.servlet.config.annotation.WebMvcConfigurer;

/** Registers {@link AiConsentInterceptor} for the API; it acts only on {@link RequiresAiConsent} methods. */
@Configuration
public class AiConsentWebConfig implements WebMvcConfigurer {

    private final AiConsentInterceptor interceptor;

    public AiConsentWebConfig(AiConsentInterceptor interceptor) {
        this.interceptor = interceptor;
    }

    @Override
    public void addInterceptors(InterceptorRegistry registry) {
        registry.addInterceptor(interceptor).addPathPatterns("/api/**");
    }
}
