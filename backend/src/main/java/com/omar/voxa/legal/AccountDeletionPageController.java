package com.omar.voxa.legal;

import java.util.Arrays;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.core.env.Environment;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.util.HtmlUtils;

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
        return ResponseEntity.ok()
                .contentType(new MediaType(MediaType.TEXT_HTML, java.nio.charset.StandardCharsets.UTF_8))
                .header(HttpHeaders.CACHE_CONTROL, "public, max-age=300")
                .header("X-Content-Type-Options", "nosniff")
                .header("Content-Security-Policy", "default-src 'none'; style-src 'unsafe-inline'")
                .body(html);
    }

    static String page(String supportEmail) {
        String contact = supportEmail.isEmpty()
                ? "the support address shown in the app's store listing"
                : "<a href=\"mailto:" + HtmlUtils.htmlEscape(supportEmail) + "\">" + HtmlUtils.htmlEscape(supportEmail)
                        + "</a>";
        return """
                <!DOCTYPE html>
                <html lang="en">
                <head>
                <meta charset="utf-8">
                <meta name="viewport" content="width=device-width, initial-scale=1">
                <title>Voxa: delete your account</title>
                <style>body{font-family:system-ui,sans-serif;max-width:40rem;margin:2rem auto;padding:0 1rem;\
                line-height:1.5;color:#1b1b1f}h1{font-size:1.5rem}</style>
                </head>
                <body>
                <h1>Delete your Voxa account</h1>
                <p>Voxa is an AI assistant app. You can delete your account and all its data yourself, at any time.</p>
                <h2>In the app</h2>
                <ol>
                <li>Open Voxa and sign in.</li>
                <li>Tap <strong>Profile</strong> (the person icon at the top of the home screen).</li>
                <li>Tap <strong>Delete account</strong>, enter your password and confirm.</li>
                </ol>
                <h2>What is deleted</h2>
                <p>Immediately and permanently: your account (email, display name, password hash), all conversations \
                and messages, all generated images and their files, your daily usage counts and every sign-in \
                session on every device.</p>
                <h2>What is kept</h2>
                <p>Nothing linked to your content. Server logs may keep an internal account id and technical events \
                (never your messages, prompts, images, email or password). The server keeps a fixed amount of log \
                (50 MB), and the oldest entries are overwritten by new ones; once the account is deleted, that id \
                no longer leads to any data.</p>
                <h2>Cannot sign in?</h2>
                <p>Write to %s from the email address of your account. We reply to that address to confirm the \
                request, then delete the account and all its data within 30 days of the request.</p>
                </body>
                </html>
                """.formatted(contact);
    }
}
