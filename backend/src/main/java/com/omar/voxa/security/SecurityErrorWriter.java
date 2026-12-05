package com.omar.voxa.security;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.omar.voxa.common.error.ErrorCode;
import com.omar.voxa.common.error.ErrorResponse;
import jakarta.servlet.http.HttpServletResponse;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.time.Clock;
import java.time.Instant;
import org.springframework.http.MediaType;

/**
 * Writes the API error body from the security filters, which run before Spring MVC and its exception handler.
 * Uses the same {@link ErrorCode} messages and {@link Clock}, so a 401 looks the same wherever it comes from.
 */
public class SecurityErrorWriter {

    private final ObjectMapper objectMapper;
    private final Clock clock;

    public SecurityErrorWriter(ObjectMapper objectMapper, Clock clock) {
        this.objectMapper = objectMapper;
        this.clock = clock;
    }

    public void write(HttpServletResponse response, ErrorCode code) throws IOException {
        response.setStatus(code.status().value());
        response.setContentType(MediaType.APPLICATION_JSON_VALUE);
        response.setCharacterEncoding(StandardCharsets.UTF_8.name());
        objectMapper.writeValue(response.getOutputStream(),
                new ErrorResponse(code.name(), code.defaultMessage(), Instant.now(clock)));
    }
}
