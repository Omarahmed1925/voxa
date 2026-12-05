package com.omar.voxa.common.error;

import jakarta.validation.ConstraintViolationException;
import java.time.Clock;
import java.time.Instant;
import java.util.stream.Collectors;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.HttpStatusCode;
import org.springframework.http.ResponseEntity;
import org.springframework.lang.Nullable;
import org.springframework.web.HttpRequestMethodNotSupportedException;
import org.springframework.web.bind.MethodArgumentNotValidException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;
import org.springframework.web.context.request.WebRequest;
import org.springframework.web.servlet.mvc.method.annotation.ResponseEntityExceptionHandler;

/**
 * Turns every exception that reaches a controller into the API error shape {@code {code, message, timestamp}}.
 *
 * <p>Extending {@link ResponseEntityExceptionHandler} keeps Spring MVC's correct status for each built-in
 * exception (404 for unknown paths, 405, 415, 400 for unreadable bodies, ...); only the body is replaced.
 * Messages are written here, never copied from exception text, so internals and stack traces cannot leak.
 */
@RestControllerAdvice
public class GlobalExceptionHandler extends ResponseEntityExceptionHandler {

    private static final Logger log = LoggerFactory.getLogger(GlobalExceptionHandler.class);

    static final String NOT_FOUND = "NOT_FOUND";
    static final String METHOD_NOT_ALLOWED = "METHOD_NOT_ALLOWED";
    static final String VALIDATION_ERROR = "VALIDATION_ERROR";
    static final String INTERNAL_ERROR = "INTERNAL_ERROR";

    private final Clock clock;

    public GlobalExceptionHandler(Clock clock) {
        this.clock = clock;
    }

    @ExceptionHandler(ConstraintViolationException.class)
    public ResponseEntity<ErrorResponse> handleConstraintViolation(ConstraintViolationException ex) {
        String message = ex.getConstraintViolations().stream()
                .map(violation -> violation.getPropertyPath() + ": " + violation.getMessage())
                .sorted()
                .collect(Collectors.joining("; "));
        return ResponseEntity.badRequest().body(error(VALIDATION_ERROR, message));
    }

    @ExceptionHandler(Exception.class)
    public ResponseEntity<ErrorResponse> handleUnexpected(Exception ex) {
        // Full details stay in the server log; the client only gets a generic message.
        log.error("Unhandled exception", ex);
        return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR)
                .body(error(INTERNAL_ERROR, "An unexpected error occurred."));
    }

    @Override
    protected ResponseEntity<Object> handleExceptionInternal(
            Exception ex, @Nullable Object body, HttpHeaders headers, HttpStatusCode statusCode, WebRequest request) {
        if (statusCode.is5xxServerError()) {
            log.error("Request failed with status {}", statusCode.value(), ex);
        } else {
            log.debug("Request rejected with status {}: {}", statusCode.value(), ex.toString());
        }
        ErrorResponse error = error(codeFor(statusCode), messageFor(ex, statusCode));
        // Headers are kept so that, for example, 405 responses still carry the Allow header.
        return ResponseEntity.status(statusCode).headers(headers).body(error);
    }

    private ErrorResponse error(String code, String message) {
        return new ErrorResponse(code, message, Instant.now(clock));
    }

    private static String codeFor(HttpStatusCode statusCode) {
        if (statusCode.value() == HttpStatus.NOT_FOUND.value()) {
            return NOT_FOUND;
        }
        if (statusCode.value() == HttpStatus.METHOD_NOT_ALLOWED.value()) {
            return METHOD_NOT_ALLOWED;
        }
        if (statusCode.value() == HttpStatus.BAD_REQUEST.value()) {
            return VALIDATION_ERROR;
        }
        if (statusCode.is5xxServerError()) {
            return INTERNAL_ERROR;
        }
        HttpStatus known = HttpStatus.resolve(statusCode.value());
        return known != null ? known.name() : "HTTP_" + statusCode.value();
    }

    private static String messageFor(Exception ex, HttpStatusCode statusCode) {
        if (ex instanceof MethodArgumentNotValidException invalid) {
            return invalid.getBindingResult().getFieldErrors().stream()
                    .map(fieldError -> fieldError.getField() + ": " + fieldError.getDefaultMessage())
                    .sorted()
                    .collect(Collectors.joining("; "));
        }
        if (ex instanceof HttpRequestMethodNotSupportedException unsupported) {
            return "Method " + unsupported.getMethod() + " is not supported for this endpoint.";
        }
        if (statusCode.value() == HttpStatus.NOT_FOUND.value()) {
            return "Resource not found.";
        }
        if (statusCode.value() == HttpStatus.BAD_REQUEST.value()) {
            return "The request is malformed or invalid.";
        }
        if (statusCode.is5xxServerError()) {
            return "An unexpected error occurred.";
        }
        HttpStatus known = HttpStatus.resolve(statusCode.value());
        return known != null ? known.getReasonPhrase() + "." : "Request failed.";
    }
}
