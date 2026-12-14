package com.omar.voxa.legal;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * {@code GET /privacy} (spec 010 AC16): the public privacy policy that the store listings and the app's AI consent
 * screen link to. The same text as {@code docs/privacy-policy.md} (LegalTextConsistencyTest checks the shared
 * phrases); static HTML like {@code /account-deletion}. The usage-count retention and the contact come from config.
 */
@RestController
public class PrivacyPolicyPageController {

    static final String PATH = "/privacy";

    private final String html;

    public PrivacyPolicyPageController(@Value("${voxa.support-email:}") String supportEmail,
            @Value("${voxa.limits.retention-days:30}") int usageRetentionDays) {
        this.html = page(supportEmail == null ? "" : supportEmail.strip(), usageRetentionDays);
    }

    @GetMapping(path = PATH, produces = MediaType.TEXT_HTML_VALUE)
    public ResponseEntity<String> page() {
        return LegalPages.respond(html);
    }

    static String page(String supportEmail, int usageRetentionDays) {
        String contact = LegalPages.contact(supportEmail);
        return LegalPages.document("Voxa privacy policy", """
                <h1>Voxa privacy policy</h1>
                <p>Voxa is an AI assistant app: you chat by typing or speaking, can hear replies read aloud and can \
                ask for images. This policy says what Voxa stores, who it shares it with and how to delete it. \
                There are no ads, no analytics and no tracking, and no data is sold.</p>
                <h2>What Voxa stores</h2>
                <ul>
                <li>Your account: email address, display name and a password hash.</li>
                <li>Your conversations: messages, replies, image prompts and generated images, kept as your history \
                until you delete them or your account.</li>
                <li>Daily usage counts: how many messages and images you sent each day, for the daily limits. Each \
                count is deleted %d days after its day.</li>
                <li>Reports you sent: the reason, an optional note and which reply or image you reported.</li>
                <li>Your AI consent record: the date and version of the AI notice you agreed to.</li>
                <li>Technical logs: an internal account id and technical events, never your messages, prompts, \
                images, email or password.</li>
                </ul>
                <h2>Voice</h2>
                <p>Voxa never receives or stores voice recordings. Your phone's speech recognition service (Google on \
                Android, Apple on iOS) turns speech into text, on the device or on its provider's servers under that \
                provider's terms. Only the text reaches Voxa, as a message. Replies are read aloud by the phone.</p>
                <h2>Google Gemini</h2>
                <p>Voxa sends the text of your messages, recent messages of the same conversation and image prompts \
                to Google Gemini, an AI service from Google, to create replies and images. Google processes this \
                data for Voxa under the Gemini API terms. On the free Gemini API tier, Google may use this content \
                to improve its products and human reviewers may read it; on a paid tier Google does not use it to \
                improve its products. Do not share anything private in a chat. Your email address, password and \
                voice recordings are never sent to Google by Voxa.</p>
                <h2>AI consent</h2>
                <p>You agree to this on the AI consent screen before your first chat. Until you agree, chat, voice \
                and images stay off and the server refuses them; Profile, sign out and account deletion still work.</p>
                <h2>Reports</h2>
                <p>You can report any AI reply or image. It is hidden for you at once and is no longer sent to \
                Google Gemini as context. The operator reviews open reports within 7 days. Reports you sent are \
                deleted with your account.</p>
                <h2>Retention</h2>
                <p>Your history stays until you delete a conversation or your account. The server keeps a fixed \
                amount of log (50 MB), and the oldest entries are overwritten by new ones. Database backups are kept \
                only as long as the hosting provider's backup period; deleted data leaves them when they expire.</p>
                <h2>Delete your account</h2>
                <p>In the app: open Profile, then Delete account. Everything listed above is deleted at once. If you \
                cannot sign in, write to %s from the email address of your account; your account and all its data \
                are deleted within 30 days of the request. Details: <a href="/account-deletion">delete your \
                account</a>.</p>
                <h2>Security</h2>
                <p>Voxa uses HTTPS, stores only a hash of your password and keeps sign-in tokens in the phone's \
                secure storage.</p>
                <h2>Children</h2>
                <p>Voxa is not meant for children under 13.</p>
                <h2>Contact</h2>
                <p>Questions about privacy: %s.</p>
                """.formatted(usageRetentionDays, contact, contact));
    }
}
