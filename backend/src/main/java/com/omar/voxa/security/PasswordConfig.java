package com.omar.voxa.security;

import java.security.SecureRandom;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.security.crypto.password.PasswordEncoder;

@Configuration
public class PasswordConfig {

    /** OWASP minimum work factor is 10; 12 costs roughly a quarter of a second per hash. */
    static final int BCRYPT_STRENGTH = 12;

    @Bean
    public PasswordEncoder passwordEncoder() {
        return new BCryptPasswordEncoder(BCRYPT_STRENGTH);
    }

    /** Source of refresh-token bytes; a bean so tests can inject a deterministic one. */
    @Bean
    public SecureRandom secureRandom() {
        return new SecureRandom();
    }
}
