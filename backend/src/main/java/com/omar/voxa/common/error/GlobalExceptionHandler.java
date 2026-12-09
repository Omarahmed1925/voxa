package com.omar.voxa.common.error;

import com.omar.voxa.ai.AiProviderBusyException;
import com.omar.voxa.ai.AiProviderErrorException;
import jakarta.validation.ConstraintViolation;
import jakarta.validation.ConstraintViolationException;
import jakarta.validation.Path;
import java.time.Clock;
import java.time.Instant;
import java.util.stream.Collectors;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.HttpStatusCode;
import org.springframework.http.MediaType;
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
    static final String VALIDATION_ERROR = ErrorCode.VALIDATION_ERROR.name();
    static final String INTERNAL_ERROR = "INTERNAL_ERROR";

    private final Clock clock;

    public GlobalExceptionHandler(Clock clock) {
        this.clock = clock;
    }

    @ExceptionHandler(ApiException.class)
    public ResponseEntity<ErrorResponse> handleApiException(ApiException ex) {
        ErrorCode code = ex.errorCode();
        // JSON even when the request accepted only text/event-stream (the stream endpoint's pre-stream errors): a preset
        // content type skips content negotiation.
        ResponseEntity.BodyBuilder response = ResponseEntity.status(code.status()).contentType(MediaType.APPLICATION_JSON);
        if (ex instanceof AiProviderBusyException busy) {
            log.warn("AI provider busy; Retry-After {}s", busy.retryAfterSeconds());
        } else if (ex instanceof AiProviderErrorException error) {
            // A fixed label only, never upstream text, prompt or reply.
            log.warn("AI provider error: {}", error.reason());
        } else if (code.status() == HttpStatus.TOO_MANY_REQUESTS) {
            // The services log who (user id) and why; this is the code only.
            log.debug("Request limited: {}", code);
        }
        ex.retryAfterHeaderSeconds().ifPresent(seconds -> response.header(HttpHeaders.RETRY_AFTER, Long.toString(seconds)));
        if (code.status() == HttpStatus.UNAUTHORIZED) {
            response.header(HttpHeaders.WWW_AUTHENTICATE, AuthChallenge.header(code, ex.challengeDescription()));
        }
        Long hint = ex.retryAfterBodySeconds().isPresent() ? ex.retryAfterBodySeconds().getAsLong() : null;
        return response.body(new ErrorResponse(code.name(), code.defaultMessage(), Instant.now(clock), hint,
                ex.resetsAt(), ex.kind()));
    }

    @ExceptionHandler(ConstraintViolationException.class)
    public ResponseEntity<ErrorResponse> handleConstraintViolation(ConstraintViolationException ex) {
        String message = ex.getConstraintViolations().stream()
                .map(violation -> leafName(violation) + ": " + violation.getMessage())
                .sorted()
                .collect(Collectors.joining("; "));
        return ResponseEntity.badRequest().contentType(MediaType.APPLICATION_JSON).body(error(VALIDATION_ERROR, message));
    }

    @ExceptionHandler(Exception.class)
    public ResponseEntity<ErrorResponse> handleUnexpected(Exception ex) {
        // Full details stay in the server log; the client only gets a generic message.
        log.error("Unhandled exception", ex);
        return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR).contentType(MediaType.APPLICATION_JSON)
                .body(error(INTERNAL_ERROR, "An unexpected error occurred."));
    }

    @Override
    protected ResponseEntity<Object> handleExceptionInternal(
            Exception ex, @Nullable Object body, HttpHeaders headers, HttpStatusCode statusCode, WebRequest request) {
        if (statusCode.is5xxServerError()) {
            log.error("Request failed with status {}", statusCode.value(), ex);
        } else {
            // Only the type: validation exception text contains rejected values (e.g. a submitted password).
            log.debug("Request rejected with status {}: {}", statusCode.value(), ex.getClass().getSimpleName());
        }
        ErrorResponse error = error(codeFor(statusCode), messageFor(ex, statusCode));
        // Headers are kept so that, for example, 405 responses still carry the Allow header.
        return ResponseEntity.status(statusCode).headers(headers).contentType(MediaType.APPLICATION_JSON).body(error);
    }

    private ErrorResponse error(String code, String message) {
        return new ErrorResponse(code, message, Instant.now(clock));
    }

    /** {@code register.request.email} becomes {@code email}: clients need the field, not the call path. */
    private static String leafName(ConstraintViolation<?> violation) {
        String leaf = null;
        for (Path.Node node : violation.getPropertyPath()) {
            if (node.getName() != null) {
                leaf = node.getName();
            }
        }
        return leaf != null ? leaf : "request";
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
            // Field name + the constraint's own message; rejected values are never echoed.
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
            return ErrorCode.VALIDATION_ERROR.defaultMessage();
        }
        if (statusCode.is5xxServerError()) {
            return "An unexpected error occurred.";
        }
        HttpStatus known = HttpStatus.resolve(statusCode.value());
        return known != null ? known.getReasonPhrase() + "." : "Request failed.";
    }
}
