package com.omar.voxa.config;

import io.swagger.v3.oas.models.OpenAPI;
import io.swagger.v3.oas.models.info.Info;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

@Configuration
public class OpenApiConfig {

    @Bean
    public OpenAPI voxaOpenApi(@Value("${voxa.version}") String version) {
        return new OpenAPI().info(new Info()
                .title("Voxa API")
                .version(version)
                .description("Backend for the Voxa voice assistant. All AI provider calls go through this API."));
    }
}
