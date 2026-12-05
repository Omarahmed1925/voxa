package com.omar.voxa.health;

import com.omar.voxa.common.error.ErrorResponse;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.media.Content;
import io.swagger.v3.oas.annotations.media.Schema;
import io.swagger.v3.oas.annotations.responses.ApiResponse;
import io.swagger.v3.oas.annotations.tags.Tag;
import java.time.Clock;
import java.time.Instant;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.MediaType;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/v1")
@Tag(name = "Health", description = "Service liveness")
public class HealthController {

    private static final String STATUS_UP = "UP";

    private final Clock clock;
    private final String version;

    public HealthController(Clock clock, @Value("${voxa.version}") String version) {
        this.clock = clock;
        this.version = version;
    }

    // Deliberately does not touch the database: this is a cheap liveness check the app calls on start.
    @GetMapping(path = "/health", produces = MediaType.APPLICATION_JSON_VALUE)
    @Operation(summary = "Liveness check", description = "Returns UP, the backend version and the server time.")
    @ApiResponse(responseCode = "200", description = "Service is up",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE,
                    schema = @Schema(implementation = HealthResponse.class)))
    @ApiResponse(responseCode = "500", description = "Unexpected server error",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE,
                    schema = @Schema(implementation = ErrorResponse.class)))
    public HealthResponse health() {
        return new HealthResponse(STATUS_UP, version, Instant.now(clock));
    }
}
