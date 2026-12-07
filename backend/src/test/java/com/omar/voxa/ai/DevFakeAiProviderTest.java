package com.omar.voxa.ai;

import static org.assertj.core.api.Assertions.assertThat;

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
    void returnsCannedText() {
        assertThat(new DevFakeAiProvider().chat("p", List.of(new AiMessage(AiMessage.Role.USER, "hi"))))
                .isEqualTo(DevFakeAiProvider.REPLY);
    }
}
