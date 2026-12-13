package com.omar.voxa.config;

import org.springframework.context.annotation.Configuration;
import org.springframework.scheduling.annotation.EnableScheduling;

/** Background housekeeping: the cleanup of expired login lockout rows (spec 008) and usage retention (stage 9). */
@Configuration
@EnableScheduling
public class SchedulingConfig {
}
