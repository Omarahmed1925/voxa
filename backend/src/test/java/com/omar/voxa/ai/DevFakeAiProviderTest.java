package com.omar.voxa.ai;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.util.ArrayList;
import java.util.List;
import org.junit.jupiter.api.Test;
import org.springframework.context.annotation.Profile;

class DevFakeAiProviderTest {

    @Test
    void neverActiveWithProd() {
        Profile profile = DevFakeAiProvider.class.getAnnotation(Profile.class);
        assertThat(profile.value()).containsExactly("dev-fake-ai & !prod");
    }

    @Test
    void streamChunksConcatenateToTheCannedReply() {
        List<String> chunks = DevFakeAiProvider.chunks(DevFakeAiProvider.STREAM_REPLY);
        assertThat(chunks).hasSizeGreaterThan(30).allSatisfy(chunk -> assertThat(chunk).isNotEmpty());
        assertThat(String.join("", chunks)).isEqualTo(DevFakeAiProvider.STREAM_REPLY);
    }

    @Test
    void failTriggerFailsMidStreamAfterSomeText() {
        List<String> deltas = new ArrayList<>();
        assertThatThrownBy(() -> new DevFakeAiProvider().stream("p",
                List.of(new AiMessage(AiMessage.Role.USER, "please " + DevFakeAiProvider.FAIL_MID_STREAM)),
                deltas::add)).isInstanceOf(AiProviderErrorException.class);
        assertThat(deltas).hasSize(DevFakeAiProvider.CHUNKS_BEFORE_FAILURE);
    }

    @Test
    void busyTriggerIsBusyWithAHintBeforeAnyText() {
        List<String> deltas = new ArrayList<>();
        assertThatThrownBy(() -> new DevFakeAiProvider().stream("p",
                List.of(new AiMessage(AiMessage.Role.USER, DevFakeAiProvider.BUSY)), deltas::add))
                .isInstanceOfSatisfying(AiProviderBusyException.class,
                        busy -> assertThat(busy.hintSeconds()).hasValue(12));
        assertThat(deltas).isEmpty();
    }

    @Test
    void returnsCannedText() {
        assertThat(new DevFakeAiProvider().chat("p", List.of(new AiMessage(AiMessage.Role.USER, "hi"))))
                .isEqualTo(DevFakeAiProvider.REPLY);
    }

    @Test
    void cannedImagesAreSmallValidPngs() {
        for (int i = 1; i <= DevFakeAiProvider.CANNED_IMAGES; i++) {
            byte[] png = DevFakeAiProvider.cannedImage(i);
            assertThat(png.length).isBetween(100, 50 * 1024);
            assertThat(com.omar.voxa.image.ImageFormat.detect(png)).hasValue(com.omar.voxa.image.ImageFormat.PNG);
        }
    }

    @Test
    void classificationIsDeterministic() {
        DevFakeAiProvider fake = new DevFakeAiProvider();
        assertThat(fake.classifyIntent("i", "Please DRAW a fox")).isEqualTo("IMAGE");
        assertThat(fake.classifyIntent("i", "a picture of the sea")).isEqualTo("IMAGE");
        assertThat(fake.classifyIntent("i", "make an image")).isEqualTo("IMAGE");
        assertThat(fake.classifyIntent("i", "what is the weather")).isEqualTo("TEXT");
    }
}
