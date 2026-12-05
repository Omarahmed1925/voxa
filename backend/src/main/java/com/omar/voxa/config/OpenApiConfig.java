package com.omar.voxa.config;

import io.swagger.v3.oas.models.Components;
import io.swagger.v3.oas.models.OpenAPI;
import io.swagger.v3.oas.models.info.Info;
import io.swagger.v3.oas.models.security.SecurityScheme;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

@Configuration
public class OpenApiConfig {

    /** Referenced by {@code @SecurityRequirement(name = BEARER_AUTH)} on protected operations. */
    public static final String BEARER_AUTH = "bearerAuth";

    @Bean
    public OpenAPI voxaOpenApi(@Value("${voxa.version}") String version) {
        return new OpenAPI()
                .info(new Info()
                        .title("Voxa API")
                        .version(version)
                        .description("Backend for the Voxa voice assistant. All AI provider calls go through this API."))
                // Swagger UI's "Authorize" button: paste the accessToken from login/register/refresh.
                .components(new Components().addSecuritySchemes(BEARER_AUTH, new SecurityScheme()
                        .type(SecurityScheme.Type.HTTP)
                        .scheme("bearer")
                        .bearerFormat("JWT")));
    }
}
