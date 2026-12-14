package com.omar.voxa.legal;

import java.nio.charset.StandardCharsets;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.util.HtmlUtils;

/**
 * Shared shell of the public legal pages ({@code /privacy}, {@code /account-deletion}): static HTML with no script, no
 * cookies and no account lookup, the same response for every request. The contact address comes from
 * {@code voxa.support-email} ({@code VOXA_SUPPORT_EMAIL}); there is no hard-coded address.
 */
final class LegalPages {

    private LegalPages() {
    }

    static ResponseEntity<String> respond(String html) {
        return ResponseEntity.ok()
                .contentType(new MediaType(MediaType.TEXT_HTML, StandardCharsets.UTF_8))
                .header(HttpHeaders.CACHE_CONTROL, "public, max-age=300")
                .header("X-Content-Type-Options", "nosniff")
                .header("Content-Security-Policy", "default-src 'none'; style-src 'unsafe-inline'")
                .body(html);
    }

    /** The support address as a mailto link, or a pointer to the store listing when none is configured (dev). */
    static String contact(String supportEmail) {
        return supportEmail.isEmpty()
                ? "the support address shown in the app's store listing"
                : "the support address <a href=\"mailto:" + HtmlUtils.htmlEscape(supportEmail) + "\">"
                        + HtmlUtils.htmlEscape(supportEmail) + "</a>";
    }

    static String document(String title, String body) {
        return """
                <!DOCTYPE html>
                <html lang="en">
                <head>
                <meta charset="utf-8">
                <meta name="viewport" content="width=device-width, initial-scale=1">
                <title>%s</title>
                <style>body{font-family:system-ui,sans-serif;max-width:40rem;margin:2rem auto;padding:0 1rem;\
                line-height:1.5;color:#1b1b1f}h1{font-size:1.5rem}h2{font-size:1.2rem}</style>
                </head>
                <body>
                %s</body>
                </html>
                """.formatted(title, body);
    }
}
