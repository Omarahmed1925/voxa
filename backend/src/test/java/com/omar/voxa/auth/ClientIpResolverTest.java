package com.omar.voxa.auth;

import static org.assertj.core.api.Assertions.assertThat;

import org.junit.jupiter.api.Test;
import org.springframework.mock.web.MockHttpServletRequest;

/** Spec 008 AC11: the socket peer unless a trusted proxy header is configured. */
class ClientIpResolverTest {

    private static MockHttpServletRequest request(String remote) {
        MockHttpServletRequest request = new MockHttpServletRequest();
        request.setRemoteAddr(remote);
        return request;
    }

    @Test
    void withoutATrustedHeaderForwardedHeadersAreIgnored() {
        MockHttpServletRequest request = request("172.18.0.1");
        request.addHeader("X-Forwarded-For", "1.2.3.4");
        request.addHeader("X-Real-IP", "5.6.7.8");

        assertThat(new ClientIpResolver("").resolve(request)).isEqualTo("172.18.0.1");
    }

    @Test
    void aTrustedHeaderUsesItsRightMostValueAndFallsBackToThePeer() {
        ClientIpResolver resolver = new ClientIpResolver("X-Forwarded-For");
        MockHttpServletRequest forwarded = request("10.0.0.2");
        forwarded.addHeader("X-Forwarded-For", "6.6.6.6, 9.9.9.9 ");
        assertThat(resolver.resolve(forwarded)).isEqualTo("9.9.9.9");

        assertThat(resolver.resolve(request("10.0.0.2"))).isEqualTo("10.0.0.2");
        MockHttpServletRequest blank = request("10.0.0.2");
        blank.addHeader("X-Forwarded-For", " ");
        assertThat(resolver.resolve(blank)).isEqualTo("10.0.0.2");
    }

    /** Stage 9 security review LOW 1: a header value that is not a plain IP literal falls back to the peer. */
    @Test
    void aTrustedHeaderValueThatIsNotAnIpLiteralFallsBackToThePeer() {
        ClientIpResolver resolver = new ClientIpResolver("X-Real-IP");
        for (String value : new String[] {"unknown", "203.0.113.5:4444", "[2001:db8::1]", "[2001:db8::1]:443",
                "fe80::1%eth0", "999.1.1.1", "1.2.3", "2001:db8::g", "example.com", "a".repeat(64), "1.2.3.4 5.6.7.8"}) {
            MockHttpServletRequest request = request("10.0.0.2");
            request.addHeader("X-Real-IP", value);
            assertThat(resolver.resolve(request)).as(value).isEqualTo("10.0.0.2");
        }
        for (String value : new String[] {"203.0.113.5", "2001:db8::1", "::ffff:198.51.100.7"}) {
            MockHttpServletRequest request = request("10.0.0.2");
            request.addHeader("X-Real-IP", value);
            assertThat(resolver.resolve(request)).as(value).isEqualTo(value);
        }
    }
}
