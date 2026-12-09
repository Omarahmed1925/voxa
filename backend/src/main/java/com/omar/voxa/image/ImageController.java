package com.omar.voxa.image;

import com.omar.voxa.common.error.ErrorResponse;
import com.omar.voxa.config.OpenApiConfig;
import com.omar.voxa.image.dto.ImagePageResponse;
import com.omar.voxa.security.AuthenticatedUser;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.media.Content;
import io.swagger.v3.oas.annotations.media.Schema;
import io.swagger.v3.oas.annotations.responses.ApiResponse;
import io.swagger.v3.oas.annotations.security.SecurityRequirement;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import java.util.UUID;
import org.springframework.core.io.Resource;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.validation.annotation.Validated;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

/** The signed-in user's generated images. Never a public static mapping of the uploads directory. */
@RestController
@Validated
@RequestMapping("/api/v1/images")
@Tag(name = "Images", description = "The signed-in user's generated images")
@SecurityRequirement(name = OpenApiConfig.BEARER_AUTH)
@ApiResponse(responseCode = "401", description = "UNAUTHORIZED / TOKEN_EXPIRED / TOKEN_INVALID",
        content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
public class ImageController {

    static final int DEFAULT_PAGE_SIZE = 30;
    static final int MAX_PAGE_SIZE = 50;
    /** Immutable, owner-only: a private (never shared-proxy) cache for a year (research 007 section 3). */
    static final String CACHE = "private, max-age=31536000, immutable";

    private final ImageQueryService imageQueryService;

    public ImageController(ImageQueryService imageQueryService) {
        this.imageQueryService = imageQueryService;
    }

    @GetMapping(produces = MediaType.APPLICATION_JSON_VALUE)
    @Operation(summary = "List images (Gallery)", description = "Newest first, keyset paged. Works whether or not "
            + "image generation is enabled.")
    @ApiResponse(responseCode = "200", description = "One page",
            content = @Content(schema = @Schema(implementation = ImagePageResponse.class)))
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR: size outside 1-50, before is not one of your "
            + "images, or malformed id", content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
    public ImagePageResponse list(
            @AuthenticationPrincipal AuthenticatedUser principal,
            @RequestParam(required = false) UUID before,
            @RequestParam(defaultValue = "" + DEFAULT_PAGE_SIZE) @Min(1) @Max(MAX_PAGE_SIZE) int size) {
        return imageQueryService.list(principal.id(), before, size);
    }

    @GetMapping("/{id}")
    @Operation(summary = "Image bytes", description = "The stored Content-Type, nosniff, a private immutable cache "
            + "and an ETag. Unknown, malformed and other users' ids are the same 404.")
    @ApiResponse(responseCode = "200", description = "The image",
            content = {@Content(mediaType = "image/png"), @Content(mediaType = "image/jpeg"),
                    @Content(mediaType = "image/webp")})
    @ApiResponse(responseCode = "304", description = "If-None-Match matched")
    @ApiResponse(responseCode = "404", description = "IMAGE_NOT_FOUND",
            content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
    public ResponseEntity<Resource> image(
            @AuthenticationPrincipal AuthenticatedUser principal,
            @PathVariable("id") String id,
            @RequestHeader(name = HttpHeaders.IF_NONE_MATCH, required = false) String ifNoneMatch) {
        ImageQueryService.ImageFile file = imageQueryService.load(principal.id(), id);
        if (file.etag().equals(ifNoneMatch)) {
            return ResponseEntity.status(HttpStatus.NOT_MODIFIED).header(HttpHeaders.CACHE_CONTROL, CACHE)
                    .eTag(file.etag()).header("X-Content-Type-Options", "nosniff").build();
        }
        // The Resource is streamed from disk by ResourceHttpMessageConverter (no byte[] copy).
        return ResponseEntity.ok()
                .contentType(MediaType.parseMediaType(file.mimeType()))
                .header(HttpHeaders.CACHE_CONTROL, CACHE)
                .eTag(file.etag())
                .header("X-Content-Type-Options", "nosniff")
                .body(file.resource());
    }
}
