package com.omar.voxa.storage;

import java.nio.file.Path;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.boot.context.properties.bind.DefaultValue;
import org.springframework.util.unit.DataSize;

/**
 * {@code voxa.storage.*}.
 *
 * @param uploadsDir    root of the stored files (a Docker volume in compose); never served statically
 * @param maxImageBytes largest decoded image accepted from the provider (spec 007 AC5)
 */
@ConfigurationProperties("voxa.storage")
public record StorageProperties(
        @DefaultValue("./uploads") Path uploadsDir,
        @DefaultValue("8MB") DataSize maxImageBytes) {
}
