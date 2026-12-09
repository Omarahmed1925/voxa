package com.omar.voxa.storage;

import java.io.IOException;
import java.nio.file.AtomicMoveNotSupportedException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.util.Optional;
import java.util.regex.Pattern;
import org.springframework.boot.context.properties.EnableConfigurationProperties;
import org.springframework.core.io.FileSystemResource;
import org.springframework.core.io.Resource;
import org.springframework.stereotype.Service;

/**
 * Files under {@code voxa.storage.uploads-dir} (OWASP File Upload cheat sheet: server-generated names, outside any
 * web root, final path checked). A key must be {@code <uuid>.<png|jpg|webp>}; the resolved path must stay inside the
 * root. Writes go to a temporary file first and are moved into place, so a reader never sees half a file.
 */
@Service
@EnableConfigurationProperties(StorageProperties.class)
public class LocalDiskStorageService implements StorageService {

    /** The only key shape accepted: lower-case UUID plus one of the fixed extensions. */
    static final Pattern KEY = Pattern.compile("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}"
            + "\\.(png|jpg|webp)$");

    private final Path root;

    public LocalDiskStorageService(StorageProperties properties) {
        this.root = properties.uploadsDir().toAbsolutePath().normalize();
    }

    @Override
    public void store(String key, byte[] bytes) {
        Path target = resolve(key).orElseThrow(() -> new IllegalArgumentException("invalid storage key"));
        try {
            Files.createDirectories(root);
            Path temp = Files.createTempFile(root, ".upload-", ".tmp");
            try {
                Files.write(temp, bytes);
                try {
                    Files.move(temp, target, StandardCopyOption.ATOMIC_MOVE);
                } catch (AtomicMoveNotSupportedException ex) {
                    Files.move(temp, target);
                }
            } finally {
                Files.deleteIfExists(temp);
            }
        } catch (IOException ex) {
            throw new StorageException("store_failed", ex);
        }
    }

    @Override
    public Optional<Resource> load(String key) {
        return resolve(key).filter(Files::isRegularFile).map(FileSystemResource::new);
    }

    @Override
    public void delete(String key) {
        Optional<Path> path = resolve(key);
        if (path.isEmpty()) {
            return;
        }
        try {
            Files.deleteIfExists(path.get());
        } catch (IOException ex) {
            throw new StorageException("delete_failed", ex);
        }
    }

    /** Empty for anything but a well-formed key whose normalized path is a direct child of the root. */
    Optional<Path> resolve(String key) {
        if (key == null || !KEY.matcher(key).matches()) {
            return Optional.empty();
        }
        Path path = root.resolve(key).normalize();
        if (!path.startsWith(root) || !root.equals(path.getParent())) {
            return Optional.empty();
        }
        return Optional.of(path);
    }
}
