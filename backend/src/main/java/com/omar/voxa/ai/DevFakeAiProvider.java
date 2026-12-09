package com.omar.voxa.ai;

import java.io.IOException;
import java.io.InputStream;
import java.io.UncheckedIOException;
import java.time.Duration;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.function.Consumer;
import org.springframework.context.annotation.Primary;
import org.springframework.context.annotation.Profile;
import org.springframework.stereotype.Component;

/**
 * Local screenshots and demos without a Gemini key: active only with the {@code dev-fake-ai} profile, and never
 * together with {@code prod}. Returns canned text; never calls out.
 *
 * <p>Streaming sends the canned reply a few words at a time, {@link #CHUNK_DELAY_MS} apart. Two dev-only triggers
 * make the failure states reproducible on a device (this class does not exist outside the dev-fake-ai profile):
 * a message containing {@link #FAIL_MID_STREAM} fails after some text; one containing {@link #BUSY} answers busy
 * with a {@link #BUSY_HINT} hint before any text.
 *
 * <p>Images (stage 7): one of {@link #CANNED_IMAGES} small bundled PNGs (picked by the prompt, so a Gallery shows
 * variety), after {@link #IMAGE_DELAY_MS}; {@link #FAIL_MID_STREAM} fails the image call. Classification is
 * deterministic: a message containing "draw", "picture" or "image" is IMAGE, anything else TEXT.
 */
@Component
@Primary
@Profile("dev-fake-ai & !prod")
public class DevFakeAiProvider implements AiProvider {

    static final String REPLY = "This is a sample reply from the local fake assistant. "
            + "Set GEMINI_API_KEY to get real answers.";

    /** Long enough to watch the bubble grow on a device: about seven seconds at the chunk delay. */
    static final String STREAM_REPLY = "Here is a sample reply from the local fake assistant, streamed a few words "
            + "at a time so you can watch it arrive. A real answer comes from Gemini once GEMINI_API_KEY is set. "
            + "Until then, this text stands in for it: it is long enough to wrap over several lines, to show how "
            + "the newest words stay in view while the reply grows, and to leave time for a screenshot of the "
            + "streaming state before the reply is complete and read aloud.";

    static final String FAIL_MID_STREAM = "#fail";
    static final String BUSY = "#busy";
    static final Duration BUSY_HINT = Duration.ofSeconds(12);

    /** Long enough to see the client's "thinking" state on a device. */
    static final long DELAY_MS = 3000;
    /** Before the first chunk: the thinking state is visible briefly. */
    static final long FIRST_CHUNK_DELAY_MS = 800;
    static final long CHUNK_DELAY_MS = 90;
    static final int WORDS_PER_CHUNK = 2;
    /** Chunks sent before the {@link #FAIL_MID_STREAM} failure. */
    static final int CHUNKS_BEFORE_FAILURE = 12;

    static final int CANNED_IMAGES = 4;
    /** Long enough to see the "Creating your image" state on a device. */
    static final long IMAGE_DELAY_MS = 4000;
    static final List<String> IMAGE_WORDS = List.of("draw", "picture", "image");

    @Override
    public GeneratedImage generateImage(String prompt) {
        pause(IMAGE_DELAY_MS);
        if (prompt.contains(FAIL_MID_STREAM)) {
            throw new AiProviderErrorException("dev_fake_failure");
        }
        if (prompt.contains(BUSY)) {
            throw new AiProviderBusyException(BUSY_HINT);
        }
        return new GeneratedImage(cannedImage(Math.floorMod(prompt.hashCode(), CANNED_IMAGES) + 1), "image/png");
    }

    @Override
    public String classifyIntent(String instruction, String userMessage) {
        String lower = userMessage.toLowerCase(Locale.ROOT);
        return IMAGE_WORDS.stream().anyMatch(lower::contains) ? "IMAGE" : "TEXT";
    }

    static byte[] cannedImage(int number) {
        try (InputStream in = DevFakeAiProvider.class.getResourceAsStream("/dev-fake-ai/canned-" + number + ".png")) {
            if (in == null) {
                throw new AiProviderErrorException("dev_fake_missing_image");
            }
            return in.readAllBytes();
        } catch (IOException ex) {
            throw new UncheckedIOException(ex);
        }
    }

    @Override
    public String chat(String systemPrompt, List<AiMessage> history) {
        pause(DELAY_MS);
        return REPLY;
    }

    @Override
    public String stream(String systemPrompt, List<AiMessage> history, Consumer<String> onDelta) {
        String prompt = history.isEmpty() ? "" : history.get(history.size() - 1).text();
        pause(FIRST_CHUNK_DELAY_MS);
        if (prompt.contains(BUSY)) {
            throw new AiProviderBusyException(BUSY_HINT);
        }
        boolean failMidStream = prompt.contains(FAIL_MID_STREAM);
        List<String> chunks = chunks(STREAM_REPLY);
        for (int i = 0; i < chunks.size(); i++) {
            if (failMidStream && i == CHUNKS_BEFORE_FAILURE) {
                throw new AiProviderErrorException("dev_fake_failure");
            }
            onDelta.accept(chunks.get(i));
            pause(CHUNK_DELAY_MS);
        }
        return STREAM_REPLY;
    }

    /** {@link #WORDS_PER_CHUNK} words per chunk, each chunk keeping its trailing space, so they concatenate back. */
    static List<String> chunks(String text) {
        List<String> chunks = new ArrayList<>();
        String[] words = text.split("(?<= )");
        for (int i = 0; i < words.length; i += WORDS_PER_CHUNK) {
            StringBuilder chunk = new StringBuilder();
            for (int j = i; j < Math.min(words.length, i + WORDS_PER_CHUNK); j++) {
                chunk.append(words[j]);
            }
            chunks.add(chunk.toString());
        }
        return chunks;
    }

    private static void pause(long millis) {
        try {
            Thread.sleep(millis);
        } catch (InterruptedException ex) {
            Thread.currentThread().interrupt();
            throw new AiProviderErrorException("cancelled");
        }
    }
}
