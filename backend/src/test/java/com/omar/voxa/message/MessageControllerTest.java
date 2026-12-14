package com.omar.voxa.message;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.ArgumentMatchers.isNull;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.omar.voxa.ai.AiProviderBusyException;
import com.omar.voxa.ai.AiProviderErrorException;
import com.omar.voxa.common.error.ConversationNotFoundException;
import com.omar.voxa.common.error.InvalidCursorException;
import com.omar.voxa.conversation.dto.ConversationResponse;
import com.omar.voxa.message.dto.ChatResponse;
import com.omar.voxa.message.dto.MessagePageResponse;
import com.omar.voxa.message.dto.MessageResponse;
import com.omar.voxa.security.JwtService;
import com.omar.voxa.support.SecurityTestConfig;
import com.omar.voxa.support.TestSecrets;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.autoconfigure.security.servlet.UserDetailsServiceAutoConfiguration;
import org.springframework.boot.test.autoconfigure.web.servlet.WebMvcTest;
import org.springframework.context.annotation.Import;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.ResultActions;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;

@WebMvcTest(controllers = MessageController.class,
        excludeAutoConfiguration = UserDetailsServiceAutoConfiguration.class)
@Import(SecurityTestConfig.class)
@TestPropertySource(properties = TestSecrets.JWT_SECRET_PROPERTY)
class MessageControllerTest {

    /** The AI consent gate's interceptor is part of the MVC slice; allowed by default (a void mock). */
    @MockitoBean
    private com.omar.voxa.user.AiConsentService aiConsentService;

    private static final UUID USER_ID = UUID.fromString("0b6f7c3e-5d0a-4c1e-9a52-3f0f3b9e2a11");
    private static final UUID CONVERSATION_ID = UUID.fromString("6a1f0c4e-2b7d-4f3a-9c55-0e8d1b2a3c4d");
    private static final String SENTINEL = "SENTINEL-CONTENT-5d1";
    private static final String BASE = "/api/v1/conversations/" + CONVERSATION_ID;
    private static final Instant T = Instant.parse("2026-12-07T10:00:00Z");

    @Autowired
    private MockMvc mockMvc;

    @Autowired
    private JwtService jwtService;

    @MockitoBean
    private ChatService chatService;

    @MockitoBean
    private ChatStreamService chatStreamService;

    private ResultActions perform(MockHttpServletRequestBuilder request) throws Exception {
        return mockMvc.perform(request.header(HttpHeaders.AUTHORIZATION,
                "Bearer " + jwtService.issueAccessToken(USER_ID)));
    }

    private ResultActions chat(String json) throws Exception {
        return perform(post(BASE + "/chat").contentType(MediaType.APPLICATION_JSON).content(json));
    }

    private static MessageResponse message(MessageRole role, String content) {
        return new MessageResponse(UUID.randomUUID(), role, MessageType.TEXT, content, null, T, false);
    }

    @Test
    void chatReturns201WithBothMessagesAndTheConversation() throws Exception {
        when(chatService.chat(USER_ID, CONVERSATION_ID, "Hello", null)).thenReturn(new ChatResponse(
                message(MessageRole.USER, "Hello"), message(MessageRole.ASSISTANT, "Hi"),
                new ConversationResponse(CONVERSATION_ID, "Hello", T, T)));

        chat("{\"content\":\"  Hello \\n\"}")
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.userMessage.role").value("USER"))
                .andExpect(jsonPath("$.userMessage.type").value("TEXT"))
                .andExpect(jsonPath("$.userMessage.imageUrl").isEmpty())
                .andExpect(jsonPath("$.assistantMessage.content").value("Hi"))
                .andExpect(jsonPath("$.conversation.title").value("Hello"));
    }

    @Test
    void newlinesAndTabsAreAllowed() throws Exception {
        when(chatService.chat(eq(USER_ID), eq(CONVERSATION_ID), anyString(), isNull())).thenReturn(new ChatResponse(
                message(MessageRole.USER, "a"), message(MessageRole.ASSISTANT, "b"),
                new ConversationResponse(CONVERSATION_ID, "a", T, T)));
        chat("{\"content\":\"line one\\n\\tline two\"}").andExpect(status().isCreated());
    }

    @ParameterizedTest
    @ValueSource(strings = {"{\"content\":\"\"}", "{\"content\":\"   \"}", "{}", "{\"content\":\"a\\u0007b\"}",
            "{\"content\":\"a\\u0000b\"}", "not json"})
    void invalidContentIs400AndNeverReachesTheService(String body) throws Exception {
        chat(body).andExpect(status().isBadRequest()).andExpect(jsonPath("$.code").value("VALIDATION_ERROR"));
        verifyNoInteractions(chatService);
    }

    @Test
    void contentOver4000CodePointsIs400ButExactly4000IsAccepted() throws Exception {
        chat("{\"content\":\"" + "\uD83D\uDE00".repeat(4001) + "\"}").andExpect(status().isBadRequest());
        when(chatService.chat(eq(USER_ID), eq(CONVERSATION_ID), anyString(), isNull())).thenReturn(new ChatResponse(
                message(MessageRole.USER, "a"), message(MessageRole.ASSISTANT, "b"),
                new ConversationResponse(CONVERSATION_ID, "a", T, T)));
        chat("{\"content\":\"" + "\uD83D\uDE00".repeat(4000) + "\"}").andExpect(status().isCreated());
    }

    @Test
    void busyIs503WithRetryAfterAndNoContentInBody() throws Exception {
        when(chatService.chat(any(), any(), any(), any())).thenThrow(new AiProviderBusyException(Duration.ofSeconds(12)));

        MvcResult result = chat("{\"content\":\"" + SENTINEL + "\"}")
                .andExpect(status().isServiceUnavailable())
                .andExpect(header().string(HttpHeaders.RETRY_AFTER, "12"))
                .andExpect(jsonPath("$.code").value("AI_PROVIDER_BUSY"))
                .andExpect(jsonPath("$.message").value("The AI is busy, try again in a moment."))
                .andExpect(jsonPath("$.retryAfterSeconds").value(12))
                .andReturn();
        assertThat(result.getResponse().getContentAsString()).doesNotContain(SENTINEL);
    }

    @Test
    void busyWithoutAnUpstreamHintKeepsTheHeaderButHasNoBodyHintAndLongHintsAreClamped() throws Exception {
        when(chatService.chat(any(), any(), any(), any())).thenThrow(new AiProviderBusyException(null));
        chat("{\"content\":\"hi\"}").andExpect(status().isServiceUnavailable())
                .andExpect(header().string(HttpHeaders.RETRY_AFTER, "30"))
                .andExpect(jsonPath("$.retryAfterSeconds").doesNotExist());

        org.mockito.Mockito.doThrow(new AiProviderBusyException(Duration.ofMinutes(5))).when(chatService)
                .chat(any(), any(), any(), any());
        chat("{\"content\":\"hi\"}").andExpect(jsonPath("$.retryAfterSeconds").value(60));
    }

    @Test
    void clientMessageIdIsPassedToTheService() throws Exception {
        UUID clientId = UUID.randomUUID();
        when(chatService.chat(USER_ID, CONVERSATION_ID, "Hello", clientId)).thenReturn(new ChatResponse(
                message(MessageRole.USER, "Hello"), message(MessageRole.ASSISTANT, "Hi"),
                new ConversationResponse(CONVERSATION_ID, "Hello", T, T)));
        chat("{\"content\":\"Hello\",\"clientMessageId\":\"" + clientId + "\"}").andExpect(status().isCreated());
    }

    @Test
    void providerErrorIs502WithNoContentInBody() throws Exception {
        when(chatService.chat(any(), any(), any(), any())).thenThrow(new AiProviderErrorException("http_400"));

        MvcResult result = chat("{\"content\":\"" + SENTINEL + "\"}")
                .andExpect(status().isBadGateway())
                .andExpect(jsonPath("$.code").value("AI_PROVIDER_ERROR"))
                .andReturn();
        assertThat(result.getResponse().getContentAsString()).doesNotContain(SENTINEL).doesNotContain("http_400");
    }

    @Test
    void unknownConversationIs404OnBothEndpoints() throws Exception {
        when(chatService.chat(any(), any(), any(), any())).thenThrow(new ConversationNotFoundException());
        when(chatService.messages(any(), any(), any(), anyInt())).thenThrow(new ConversationNotFoundException());

        String chatBody = chat("{\"content\":\"hi\"}").andExpect(status().isNotFound())
                .andExpect(jsonPath("$.code").value("CONVERSATION_NOT_FOUND")).andReturn().getResponse()
                .getContentAsString();
        String getBody = perform(get(BASE + "/messages")).andExpect(status().isNotFound())
                .andExpect(jsonPath("$.code").value("CONVERSATION_NOT_FOUND")).andReturn().getResponse()
                .getContentAsString();
        assertThat(chatBody.replaceAll("\"timestamp\":\"[^\"]+\"", ""))
                .isEqualTo(getBody.replaceAll("\"timestamp\":\"[^\"]+\"", ""));
    }

    @Test
    void noTokenIs401() throws Exception {
        mockMvc.perform(get(BASE + "/messages")).andExpect(status().isUnauthorized());
        mockMvc.perform(post(BASE + "/chat").contentType(MediaType.APPLICATION_JSON).content("{\"content\":\"x\"}"))
                .andExpect(status().isUnauthorized());
        verifyNoInteractions(chatService);
    }

    @Test
    void messagesDefaultsToSize30() throws Exception {
        when(chatService.messages(USER_ID, CONVERSATION_ID, null, 30))
                .thenReturn(new MessagePageResponse(List.of(message(MessageRole.USER, "a")), 30, false));

        perform(get(BASE + "/messages")).andExpect(status().isOk())
                .andExpect(jsonPath("$.items[0].content").value("a"))
                .andExpect(jsonPath("$.size").value(30))
                .andExpect(jsonPath("$.hasMore").value(false));
    }

    @ParameterizedTest
    @ValueSource(strings = {"size=0", "size=51", "size=abc", "before=not-a-uuid"})
    void badPagingParamsAre400(String query) throws Exception {
        perform(get(BASE + "/messages?" + query)).andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("VALIDATION_ERROR"));
        verifyNoInteractions(chatService);
    }

    @Test
    void foreignCursorIs400() throws Exception {
        UUID before = UUID.randomUUID();
        when(chatService.messages(eq(USER_ID), eq(CONVERSATION_ID), eq(before), anyInt()))
                .thenThrow(new InvalidCursorException());
        perform(get(BASE + "/messages?before=" + before)).andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("VALIDATION_ERROR"));
    }

    @Test
    void malformedConversationIdIs400() throws Exception {
        perform(get("/api/v1/conversations/nope/messages")).andExpect(status().isBadRequest());
        verifyNoInteractions(chatService);
    }
}
