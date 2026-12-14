package com.omar.voxa.config;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.omar.voxa.security.ActiveUserCheck;
import com.omar.voxa.security.JwtAuthenticationFilter;
import com.omar.voxa.security.JwtProperties;
import com.omar.voxa.security.JwtService;
import com.omar.voxa.security.RestAccessDeniedHandler;
import com.omar.voxa.security.RestAuthenticationEntryPoint;
import com.omar.voxa.security.SecurityErrorWriter;
import jakarta.servlet.DispatcherType;
import java.time.Clock;
import org.springframework.boot.context.properties.EnableConfigurationProperties;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.core.env.Environment;
import org.springframework.http.HttpMethod;
import org.springframework.security.config.Customizer;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.annotation.web.configurers.AbstractHttpConfigurer;
import org.springframework.security.config.http.SessionCreationPolicy;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.security.web.authentication.UsernamePasswordAuthenticationFilter;

/**
 * Stateless JWT security. Auth endpoints, health and Swagger are public; everything else needs a valid
 * access token. Web slice tests import this class to run against the real chain.
 */
@Configuration
@EnableConfigurationProperties(JwtProperties.class)
public class SecurityConfig {

    private static final String[] SWAGGER_PATHS = {
        "/v3/api-docs/**", "/v3/api-docs.yaml", "/swagger-ui/**", "/swagger-ui.html"
    };

    @Bean
    public JwtService jwtService(JwtProperties properties, Clock clock, Environment environment) {
        return new JwtService(properties, clock, environment);
    }

    @Bean
    public SecurityFilterChain securityFilterChain(HttpSecurity http, JwtService jwtService, ObjectMapper objectMapper,
                                                   Clock clock, ActiveUserCheck activeUserCheck) throws Exception {
        SecurityErrorWriter errorWriter = new SecurityErrorWriter(objectMapper, clock);
        http
                // Bearer tokens in a header, no cookies: there is no ambient credential for CSRF to abuse.
                .csrf(AbstractHttpConfigurer::disable)
                // Uses the Spring MVC CORS mappings (DevCorsConfig in the dev profile; none in prod).
                .cors(Customizer.withDefaults())
                .sessionManagement(session -> session.sessionCreationPolicy(SessionCreationPolicy.STATELESS))
                .requestCache(AbstractHttpConfigurer::disable)
                .httpBasic(AbstractHttpConfigurer::disable)
                .formLogin(AbstractHttpConfigurer::disable)
                .logout(AbstractHttpConfigurer::disable)
                .authorizeHttpRequests(auth -> auth
                        // The AuthorizationFilter runs on every dispatch. The REQUEST dispatch of a streamed
                        // response was already authorized; its ASYNC re-dispatch at stream end carries no
                        // authentication (the JWT filter runs once per request and nothing is saved in a session),
                        // so it would answer 401 on a committed text/event-stream response. ERROR dispatches render
                        // the container error body only.
                        .dispatcherTypeMatchers(DispatcherType.ASYNC, DispatcherType.ERROR).permitAll()
                        .requestMatchers(HttpMethod.POST, "/api/v1/auth/**").permitAll()
                        .requestMatchers(HttpMethod.GET, "/api/v1/health").permitAll()
                        // The public account-deletion page for the Google Play listing (spec 008 AC24).
                        .requestMatchers(HttpMethod.GET, "/account-deletion").permitAll()
                        // The public privacy policy (spec 010 AC16), linked from the stores and the consent screen.
                        .requestMatchers(HttpMethod.GET, "/privacy").permitAll()
                        .requestMatchers(SWAGGER_PATHS).permitAll()
                        // Container error forwards must not be turned into 401s.
                        .requestMatchers("/error").permitAll()
                        .anyRequest().authenticated())
                .exceptionHandling(errors -> errors
                        .authenticationEntryPoint(new RestAuthenticationEntryPoint(errorWriter))
                        .accessDeniedHandler(new RestAccessDeniedHandler(errorWriter)))
                // Not a bean on purpose: a Filter bean would also be registered as a servlet filter and run twice.
                .addFilterBefore(new JwtAuthenticationFilter(jwtService, activeUserCheck),
                        UsernamePasswordAuthenticationFilter.class);
        return http.build();
    }
}
