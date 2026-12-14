package com.omar.voxa.conversation;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.ArgumentMatchers.isNull;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.omar.voxa.common.error.ConversationNotFoundException;
import com.omar.voxa.conversation.dto.ConversationPageResponse;
import com.omar.voxa.conversation.dto.ConversationResponse;
import com.omar.voxa.security.JwtService;
import com.omar.voxa.support.SecurityTestConfig;
import com.omar.voxa.support.TestSecrets;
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

@WebMvcTest(controllers = ConversationController.class,
        excludeAutoConfiguration = UserDetailsServiceAutoConfiguration.class)
@Import(SecurityTestConfig.class)
@TestPropertySource(properties = TestSecrets.JWT_SECRET_PROPERTY)
class ConversationControllerTest {

    /** The AI consent gate's interceptor is part of the MVC slice; allowed by default (a void mock). */
    @MockitoBean
    private com.omar.voxa.user.AiConsentService aiConsentService;

    private static final UUID USER_ID = UUID.fromString("0b6f7c3e-5d0a-4c1e-9a52-3f0f3b9e2a11");
    private static final UUID CONVERSATION_ID = UUID.fromString("6a1f0c4e-2b7d-4f3a-9c55-0e8d1b2a3c4d");
    private static final UUID RANDOM_ID = UUID.fromString("9e9e9e9e-1111-4222-8333-444455556666");
    private static final String SENTINEL = "SENTINEL-TITLE-9f3";
    private static final String BASE = "/api/v1/conversations";
    private static final Instant T = Instant.parse("2026-12-06T10:00:00Z");

    @Autowired
    private MockMvc mockMvc;

    @Autowired
    private JwtService jwtService;

    @MockitoBean
    private ConversationService conversationService;

    private ResultActions perform(MockHttpServletRequestBuilder request) throws Exception {
        return mockMvc.perform(request.header(HttpHeaders.AUTHORIZATION,
                "Bearer " + jwtService.issueAccessToken(USER_ID)));
    }

    private static MockHttpServletRequestBuilder json(MockHttpServletRequestBuilder request, String body) {
        return request.contentType(MediaType.APPLICATION_JSON).content(body);
    }

    private static ConversationResponse item(String title) {
        return new ConversationResponse(CONVERSATION_ID, title, T, T);
    }

    private static void expect400(ResultActions actions) throws Exception {
        actions.andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("VALIDATION_ERROR"))
                .andExpect(jsonPath("$.timestamp").value("2026-12-05T21:30:00.123Z"));
    }

    // ---- GET ----

    @Test
    void listUsesDefaultPagingAndTheTokensUser() throws Exception {
        when(conversationService.list(USER_ID, 0, 20))
                .thenReturn(new ConversationPageResponse(List.of(item("Trip ideas")), 0, 20, false));

        perform(get(BASE))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.items[0].id").value(CONVERSATION_ID.toString()))
                .andExpect(jsonPath("$.items[0].title").value("Trip ideas"))
                .andExpect(jsonPath("$.items[0].createdAt").value("2026-12-06T10:00:00Z"))
                .andExpect(jsonPath("$.items[0].updatedAt").value("2026-12-06T10:00:00Z"))
                .andExpect(jsonPath("$.items[0].userId").doesNotExist())
                .andExpect(jsonPath("$.page").value(0))
                .andExpect(jsonPath("$.size").value(20))
                .andExpect(jsonPath("$.hasNext").value(false));
    }

    @Test
    void listAcceptsTheBoundaries() throws Exception {
        when(conversationService.list(any(), anyInt(), anyInt()))
                .thenReturn(new ConversationPageResponse(List.of(), 3, 50, false));

        perform(get(BASE).param("page", "3").param("size", "50")).andExpect(status().isOk());
        perform(get(BASE).param("size", "1")).andExpect(status().isOk());
        verify(conversationService).list(USER_ID, 3, 50);
        verify(conversationService).list(USER_ID, 0, 1);
    }

    @Test
    void badPagingIs400() throws Exception {
        expect400(perform(get(BASE).param("size", "51")));
        expect400(perform(get(BASE).param("size", "0")));
        expect400(perform(get(BASE).param("page", "-1")));
        expect400(perform(get(BASE).param("page", "first")));
        verifyNoInteractions(conversationService);
    }

    @Test
    void noTokenIs401OnEveryVerb() throws Exception {
        for (MockHttpServletRequestBuilder request : List.of(get(BASE), post(BASE),
                json(patch(BASE + "/" + CONVERSATION_ID), "{\"title\":\"x\"}"), delete(BASE + "/" + CONVERSATION_ID))) {
            mockMvc.perform(request)
                    .andExpect(status().isUnauthorized())
                    .andExpect(jsonPath("$.code").value("UNAUTHORIZED"));
        }
        verifyNoInteractions(conversationService);
    }

    // ---- POST ----

    @Test
    void createWithoutBodyOrWithBlankTitlePassesNullForTheDefault() throws Exception {
        when(conversationService.create(eq(USER_ID), isNull())).thenReturn(item("New chat"));

        perform(post(BASE))
                .andExpect(status().isCreated())
                .andExpect(header().string(HttpHeaders.LOCATION, "http://localhost" + BASE + "/" + CONVERSATION_ID))
                .andExpect(jsonPath("$.title").value("New chat"));
        perform(json(post(BASE), "{}")).andExpect(status().isCreated());
        perform(json(post(BASE), "{\"title\":\"   \"}")).andExpect(status().isCreated());
        verify(conversationService, org.mockito.Mockito.times(3)).create(eq(USER_ID), isNull());
    }

    @Test
    void createTrimsAndAccepts100CodePointsIncludingEmoji() throws Exception {
        String hundred = "😀".repeat(10) + "a".repeat(90); // 10 emoji = 20 UTF-16 chars
        when(conversationService.create(USER_ID, hundred)).thenReturn(item(hundred));

        perform(json(post(BASE), "{\"title\":\"  " + hundred + "  \"}")).andExpect(status().isCreated());
        verify(conversationService).create(USER_ID, hundred);
    }

    @Test
    void createRejects101CodePointsAndControlCharacters() throws Exception {
        expect400(perform(json(post(BASE), "{\"title\":\"" + "a".repeat(101) + "\"}")));
        expect400(perform(json(post(BASE), "{\"title\":\"a\\u0000b\"}")));
        expect400(perform(json(post(BASE), "{\"title\":\"line\\nbreak\"}")));
        expect400(perform(json(post(BASE), "{\"title\":\"c1\\u0085x\"}")));
        expect400(perform(json(post(BASE), "{\"title\":")));
        verifyNoInteractions(conversationService);
    }

    // ---- PATCH ----

    @Test
    void renameTrimsAndReturnsTheItem() throws Exception {
        when(conversationService.rename(USER_ID, CONVERSATION_ID, "Renamed")).thenReturn(item("Renamed"));

        perform(json(patch(BASE + "/" + CONVERSATION_ID), "{\"title\":\"  Renamed \"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.title").value("Renamed"));
    }

    @ParameterizedTest
    @ValueSource(strings = {"{}", "{\"title\":null}", "{\"title\":\"\"}", "{\"title\":\"   \"}",
            "{\"title\":\"tab\\tinside\"}"})
    void renameRejectsBlankMissingAndControlCharacters(String body) throws Exception {
        expect400(perform(json(patch(BASE + "/" + CONVERSATION_ID), body)));
        verifyNoInteractions(conversationService);
    }

    @Test
    void renameRejects101CodePointsWithoutEchoingTheTitle() throws Exception {
        String tooLong = SENTINEL + "x".repeat(101 - SENTINEL.length());
        MvcResult result = perform(json(patch(BASE + "/" + CONVERSATION_ID), "{\"title\":\"" + tooLong + "\"}"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("title: must be between 1 and 100 characters"))
                .andReturn();
        assertThat(result.getResponse().getContentAsString()).doesNotContain(SENTINEL);
    }

    // ---- 404 / 400 on ids ----

    @Test
    void foreignAndRandomIdsAnswerTheSame404WithoutEchoingIdOrTitle() throws Exception {
        when(conversationService.rename(eq(USER_ID), any(), any())).thenThrow(new ConversationNotFoundException());
        org.mockito.Mockito.doThrow(new ConversationNotFoundException())
                .when(conversationService).delete(eq(USER_ID), any());

        String foreign = perform(json(patch(BASE + "/" + CONVERSATION_ID), "{\"title\":\"" + SENTINEL + "\"}"))
                .andExpect(status().isNotFound()).andReturn().getResponse().getContentAsString();
        String random = perform(json(patch(BASE + "/" + RANDOM_ID), "{\"title\":\"" + SENTINEL + "\"}"))
                .andExpect(status().isNotFound()).andReturn().getResponse().getContentAsString();
        String deleted = perform(delete(BASE + "/" + RANDOM_ID))
                .andExpect(status().isNotFound())
                .andExpect(jsonPath("$.code").value("CONVERSATION_NOT_FOUND"))
                .andExpect(jsonPath("$.message").value("Conversation not found."))
                .andReturn().getResponse().getContentAsString();

        assertThat(foreign).isEqualTo(random).isEqualTo(deleted);
        assertThat(foreign).doesNotContain(SENTINEL).doesNotContain(CONVERSATION_ID.toString())
                .doesNotContain(RANDOM_ID.toString());
    }

    @Test
    void malformedIdIs400() throws Exception {
        expect400(perform(delete(BASE + "/not-a-uuid")));
        expect400(perform(json(patch(BASE + "/123"), "{\"title\":\"x\"}")));
        verifyNoInteractions(conversationService);
    }

    @Test
    void deleteIs204() throws Exception {
        perform(delete(BASE + "/" + CONVERSATION_ID)).andExpect(status().isNoContent());
        verify(conversationService).delete(USER_ID, CONVERSATION_ID);
    }
}
