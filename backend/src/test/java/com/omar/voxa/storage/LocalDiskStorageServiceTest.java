package com.omar.voxa.storage;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.springframework.util.unit.DataSize;

/** Spec 007 AC6: server-generated keys only; nothing outside the uploads directory is ever reachable. */
class LocalDiskStorageServiceTest {

    @TempDir
    Path temp;

    private LocalDiskStorageService storage(Path root) {
        return new LocalDiskStorageService(new StorageProperties(root, DataSize.ofMegabytes(8)));
    }

    @Test
    void storesLoadsAndDeletesByKey() throws IOException {
        Path root = temp.resolve("uploads");
        LocalDiskStorageService storage = storage(root);
        String key = UUID.randomUUID() + ".png";

        storage.store(key, new byte[] {1, 2, 3});

        assertThat(storage.load(key)).hasValueSatisfying(resource -> {
            try {
                assertThat(resource.getContentAsByteArray()).containsExactly(1, 2, 3);
            } catch (IOException ex) {
                throw new AssertionError(ex);
            }
        });
        try (var files = Files.list(root)) {
            assertThat(files).extracting(path -> path.getFileName().toString()).containsExactly(key);
        }
        storage.delete(key);
        assertThat(storage.load(key)).isEmpty();
        storage.delete(key);
    }

    @Test
    void traversalStyleKeysCannotReadOrWriteOutsideTheRoot() throws IOException {
        Path root = temp.resolve("uploads");
        Files.createDirectories(root);
        Path secret = temp.resolve("secret.png");
        Files.writeString(secret, "outside");
        Files.writeString(temp.resolve(UUID.randomUUID() + ".png"), "sibling");
        LocalDiskStorageService storage = storage(root);

        for (String key : new String[] {"../secret.png", "..\\secret.png", "/etc/passwd", secret.toString(),
                "%2e%2e/secret.png", "secret.png", UUID.randomUUID() + ".svg", UUID.randomUUID() + ".png/../../x",
                UUID.randomUUID().toString().toUpperCase() + ".png", "", null}) {
            assertThat(storage.load(key)).as(String.valueOf(key)).isEmpty();
            assertThat(storage.resolve(key)).as(String.valueOf(key)).isEmpty();
        }
        assertThatThrownBy(() -> storage.store("../secret.png", new byte[] {1}))
                .isInstanceOf(IllegalArgumentException.class);
        storage.delete("../secret.png");
        assertThat(Files.readString(secret)).isEqualTo("outside");
    }

    @Test
    void aValidKeyAlwaysResolvesToADirectChildOfTheRoot() {
        Path root = temp.resolve("a/../uploads");
        LocalDiskStorageService storage = storage(root);
        String key = UUID.randomUUID() + ".webp";

        assertThat(storage.resolve(key)).hasValueSatisfying(path ->
                assertThat(path.getParent()).isEqualTo(temp.resolve("uploads").toAbsolutePath().normalize()));
    }
}
