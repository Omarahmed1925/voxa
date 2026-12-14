package com.omar.voxa.legal;

import java.util.Arrays;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.core.env.Environment;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * {@code GET /account-deletion} (spec 008 AC24): the public page the Google Play "Delete account URL" points to.
 * Static HTML, no script, no cookies, no account lookup (it says nothing about whether any account exists). The support
 * address comes from {@code voxa.support-email} ({@code VOXA_SUPPORT_EMAIL}); the prod profile refuses to start
 * without one.
 */
@RestController
public class AccountDeletionPageController {

    static final String PATH = "/account-deletion";

    private final String html;

    public AccountDeletionPageController(@Value("${voxa.support-email:}") String supportEmail, Environment environment) {
        String email = supportEmail == null ? "" : supportEmail.strip();
        if (email.isEmpty() && Arrays.asList(environment.getActiveProfiles()).contains("prod")) {
            throw new IllegalStateException("voxa.support-email (VOXA_SUPPORT_EMAIL) must be set in the prod profile");
        }
        this.html = page(email);
    }

    @GetMapping(path = PATH, produces = MediaType.TEXT_HTML_VALUE)
    public ResponseEntity<String> page() {
        return LegalPages.respond(html);
    }

    static String page(String supportEmail) {
        // Keep in step with /privacy (PrivacyPolicyPageController) and docs/privacy-policy.md: LegalTextConsistencyTest
        // checks the shared phrases in all three.
        return LegalPages.document("Voxa: delete your account", """
                <h1>Delete your Voxa account</h1>
                <p>Voxa is an AI assistant app. You can delete your account and all its data yourself, at any time.</p>
                <h2>In the app</h2>
                <ol>
                <li>Open Voxa and sign in.</li>
                <li>Open Profile (the person icon at the top of the home screen).</li>
                <li>Tap Delete account, enter your password and confirm.</li>
                </ol>
                <h2>What is deleted</h2>
                <p>Immediately and permanently: your account (email address, display name, password hash), all \
                conversations and messages, all generated images and their files, Daily usage counts, Reports you \
                sent, your AI consent record and every sign-in session on every device.</p>
                <p>Voxa sends the text of your messages and image prompts to Google Gemini to create replies and \
                images, only after you agree on the AI consent screen. On the free Gemini API tier, Google may use \
                this content to improve its products and human reviewers may read it. Voxa never receives or \
                stores voice recordings: your phone's speech recognition turns speech into text.</p>
                <h2>What is kept</h2>
                <p>Nothing linked to your content. Server logs may keep an internal account id and technical events \
                (never your messages, prompts, images, email or password). The server keeps a fixed amount of log \
                (50 MB), and the oldest entries are overwritten by new ones; once the account is deleted, that id \
                no longer leads to any data. Database backups are kept only as long as the hosting provider's \
                backup period; deleted data leaves them when they expire.</p>
                <h2>Cannot sign in?</h2>
                <p>Write to %s from the email address of your account. We reply to that address to confirm the \
                request, and your account and all its data are deleted within 30 days of the request.</p>
                <p>More: <a href="/privacy">Voxa privacy policy</a>.</p>
                """.formatted(LegalPages.contact(supportEmail)));
    }
}
