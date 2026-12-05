package com.omar.voxa;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.boot.autoconfigure.security.servlet.UserDetailsServiceAutoConfiguration;

// UserDetailsServiceAutoConfiguration is excluded so Boot does not create an in-memory user
// and log a "generated security password". Requests are authenticated by JwtAuthenticationFilter instead.
@SpringBootApplication(exclude = UserDetailsServiceAutoConfiguration.class)
public class VoxaApplication {

    public static void main(String[] args) {
        SpringApplication.run(VoxaApplication.class, args);
    }
}
