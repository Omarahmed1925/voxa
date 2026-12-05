package com.omar.voxa.config;

import java.time.Clock;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

@Configuration
public class ClockConfig {

    // A Clock bean (instead of Instant.now()) lets tests pin time deterministically.
    @Bean
    public Clock clock() {
        return Clock.systemUTC();
    }
}
