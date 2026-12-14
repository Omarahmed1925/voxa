package com.omar.voxa.image;

import com.omar.voxa.common.error.ImageNotFoundException;
import com.omar.voxa.common.error.InvalidCursorException;
import com.omar.voxa.image.dto.ImageItemResponse;
import com.omar.voxa.image.dto.ImagePageResponse;
import com.omar.voxa.report.ReportedContent;
import com.omar.voxa.storage.StorageService;
import java.util.List;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;
import org.springframework.core.io.Resource;
import org.springframework.data.domain.PageRequest;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Reading the owner's images: the Gallery list and the bytes. Works regardless of the image flag, so images made
 * earlier stay viewable after it is switched off (spec 007 AC7, AC26). Logs carry ids only.
 */
@Service
public class ImageQueryService {

    private final ImageRepository imageRepository;
    private final StorageService storageService;
    private final ReportedContent reportedContent;

    public ImageQueryService(ImageRepository imageRepository, StorageService storageService,
            ReportedContent reportedContent) {
        this.imageRepository = imageRepository;
        this.storageService = storageService;
        this.reportedContent = reportedContent;
    }

    /** The bytes to serve: the stored file, its stored Content-Type and a strong ETag (images never change). */
    public record ImageFile(Resource resource, String mimeType, String etag) {
    }

    @Transactional(readOnly = true)
    public ImagePageResponse list(UUID userId, UUID before, int size) {
        PageRequest limit = PageRequest.of(0, size + 1);
        List<ImageRow> rows;
        if (before == null) {
            rows = imageRepository.findLatest(userId, limit);
        } else {
            Image cursor = imageRepository.findByIdAndUserId(before, userId).orElseThrow(InvalidCursorException::new);
            rows = imageRepository.findBefore(userId, cursor.getCreatedAt(), cursor.getId(), limit);
        }
        boolean hasMore = rows.size() > size;
        List<ImageRow> page = rows.subList(0, Math.min(size, rows.size()));
        Set<UUID> reported = reportedContent.reportedImages(userId, page.stream().map(ImageRow::id).toList());
        return new ImagePageResponse(page.stream()
                .map(row -> ImageItemResponse.from(row, reported.contains(row.id()))).toList(), hasMore);
    }

    /**
     * @param rawId the path segment as sent; malformed, unknown, foreign and file-missing ids are the same
     *              {@link ImageNotFoundException}
     */
    @Transactional(readOnly = true)
    public ImageFile load(UUID userId, String rawId) {
        UUID id = parse(rawId).orElseThrow(ImageNotFoundException::new);
        Image image = imageRepository.findByIdAndUserId(id, userId).orElseThrow(ImageNotFoundException::new);
        Resource resource = storageService.load(image.getStorageKey()).orElseThrow(ImageNotFoundException::new);
        return new ImageFile(resource, image.getMimeType(), "\"" + image.getId() + "\"");
    }

    private static Optional<UUID> parse(String rawId) {
        if (rawId == null || rawId.length() != 36) {
            return Optional.empty();
        }
        try {
            return Optional.of(UUID.fromString(rawId));
        } catch (IllegalArgumentException ex) {
            return Optional.empty();
        }
    }
}
