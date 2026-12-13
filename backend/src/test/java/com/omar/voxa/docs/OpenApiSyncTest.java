package com.omar.voxa.docs;

import static org.assertj.core.api.Assertions.assertThat;
import static org.junit.jupiter.api.Assertions.fail;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ArrayNode;
import com.fasterxml.jackson.databind.node.ObjectNode;
import com.fasterxml.jackson.databind.node.TextNode;
import com.fasterxml.jackson.dataformat.yaml.YAMLMapper;
import com.omar.voxa.PostgresIntegrationTestBase;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.Iterator;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeSet;
import org.junit.jupiter.api.Assumptions;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.web.bind.annotation.RequestMethod;
import org.springframework.web.method.HandlerMethod;
import org.springframework.web.servlet.mvc.method.RequestMappingInfo;
import org.springframework.web.servlet.mvc.method.annotation.RequestMappingHandlerMapping;

/**
 * Spec 009 AC5-AC7: {@code docs/openapi.yaml} is the springdoc output of this code, and every controller route is in
 * it. Both are parsed into trees and compared after normalising (the generated server URL is dropped, object key
 * order is ignored, tags are sorted); a drift fails with the list of differing JSON pointers.
 *
 * <p>Regenerate the file after an API change (README "Running tests"):
 * {@code ./mvnw test -Dtest=OpenApiSyncTest -Dvoxa.openapi.write=true} (the repository root must be visible as
 * {@code ..}). When only {@code backend/} is mounted (the backend-only Docker command) the file is not visible and the
 * test is skipped with that reason; in CI ({@code CI=true}) it fails instead.
 */
class OpenApiSyncTest extends PostgresIntegrationTestBase {

    static final Path FILE = Path.of("..", "docs", "openapi.yaml");
    private static final String HEADER = """
            # Generated from the backend's springdoc output (/v3/api-docs.yaml); checked by OpenApiSyncTest.
            # Regenerate after any API change: cd backend && ./mvnw test -Dtest=OpenApiSyncTest -Dvoxa.openapi.write=true
            """;
    private static final YAMLMapper YAML = new YAMLMapper();

    @LocalServerPort
    private int port;

    @Autowired
    @Qualifier("requestMappingHandlerMapping")
    private RequestMappingHandlerMapping mappings;

    private final HttpClient http = HttpClient.newHttpClient();
    private final ObjectMapper json = new ObjectMapper();

    @BeforeEach
    void docsAreVisible() throws Exception {
        boolean visible = Files.isRegularFile(FILE) || Boolean.getBoolean("voxa.openapi.write");
        if (!visible && System.getenv("CI") != null) {
            fail(FILE.toAbsolutePath() + " is missing: CI must check out the whole repository");
        }
        Assumptions.assumeTrue(visible, "docs/ is not visible from backend/ (backend-only mount); CI runs this test");
        if (Boolean.getBoolean("voxa.openapi.write") && !written) {
            String generated = get("/v3/api-docs.yaml").replaceFirst("http://localhost:[0-9]+", "http://localhost:8080");
            Files.writeString(FILE, HEADER + generated, StandardCharsets.UTF_8);
            written = true;
        }
    }

    /** The file is regenerated once per run, before the first test reads it. */
    private static boolean written;

    private String get(String path) throws Exception {
        HttpResponse<String> response = http.send(HttpRequest.newBuilder(URI.create("http://localhost:" + port + path))
                .build(), HttpResponse.BodyHandlers.ofString(StandardCharsets.UTF_8));
        assertThat(response.statusCode()).isEqualTo(200);
        return response.body();
    }

    @Test
    void docsOpenapiYamlMatchesTheSpringdocOutput() throws Exception {
        JsonNode live = normalise(json.readTree(get("/v3/api-docs")));
        JsonNode file = normalise(YAML.readTree(Files.readString(FILE, StandardCharsets.UTF_8)));

        List<String> drift = diff(file, live);
        if (!drift.isEmpty()) {
            fail("docs/openapi.yaml is out of sync with the backend (file vs code), regenerate it:\n  "
                    + String.join("\n  ", drift.subList(0, Math.min(40, drift.size())))
                    + (drift.size() > 40 ? "\n  ... " + (drift.size() - 40) + " more" : ""));
        }
    }

    /** Negative control: a mutated copy of the file is reported, with readable pointers. */
    @Test
    void aMutatedCopyIsReportedAsDrift() throws Exception {
        JsonNode file = normalise(YAML.readTree(Files.readString(FILE, StandardCharsets.UTF_8)));
        ObjectNode mutated = file.deepCopy();
        ((ObjectNode) mutated.get("paths")).remove("/api/v1/me/usage");
        ((ObjectNode) mutated.get("info")).put("version", "9.9.9");

        assertThat(diff(file, file)).isEmpty();
        assertThat(diff(mutated, file)).contains("/paths/~1api~1v1~1me~1usage: only in code",
                "/info/version: \"9.9.9\" (file) vs \"0.1.0\" (code)");
    }

    /** Spec 009 AC5 and AC7: every route of every controller is documented, with the stage 7-8 error codes. */
    @Test
    void everyControllerRouteAndTheStageSevenAndEightErrorCodesAreInTheFile() throws Exception {
        JsonNode file = YAML.readTree(Files.readString(FILE, StandardCharsets.UTF_8));
        Set<String> documented = new TreeSet<>();
        file.get("paths").fields().forEachRemaining(path -> path.getValue().fieldNames()
                .forEachRemaining(method -> documented.add(method.toUpperCase() + " " + path.getKey())));

        Set<String> routes = new TreeSet<>();
        for (Map.Entry<RequestMappingInfo, HandlerMethod> entry : mappings.getHandlerMethods().entrySet()) {
            if (!entry.getValue().getBeanType().getPackageName().startsWith("com.omar.voxa")) {
                continue;
            }
            for (String pattern : entry.getKey().getPatternValues()) {
                for (RequestMethod method : entry.getKey().getMethodsCondition().getMethods()) {
                    routes.add(method.name() + " " + pattern);
                }
            }
        }
        assertThat(routes).hasSizeGreaterThanOrEqualTo(20);
        assertThat(documented).containsAll(routes);

        JsonNode codes = file.at("/components/schemas/ErrorResponse/properties/code/enum");
        List<String> listed = new ArrayList<>();
        codes.forEach(code -> listed.add(code.asText()));
        assertThat(listed).contains("DAILY_LIMIT_REACHED", "IMAGE_GENERATION_DISABLED", "IMAGE_NOT_FOUND",
                "TOO_MANY_STREAMS", "IMAGE_IN_PROGRESS", "RATE_LIMITED", "PASSWORD_INCORRECT");
    }

    static JsonNode normalise(JsonNode root) {
        ObjectNode copy = root.deepCopy();
        copy.remove("servers");
        if (copy.get("tags") instanceof ArrayNode tags) {
            List<JsonNode> sorted = new ArrayList<>();
            tags.forEach(sorted::add);
            sorted.sort(Comparator.comparing(tag -> tag.path("name").asText()));
            tags.removeAll();
            tags.addAll(sorted);
        }
        return copy;
    }

    /** Differences as JSON pointers; object key order is ignored, arrays compare element by element. */
    static List<String> diff(JsonNode file, JsonNode code) {
        List<String> out = new ArrayList<>();
        diff("", file, code, out);
        return out;
    }

    private static void diff(String at, JsonNode file, JsonNode code, List<String> out) {
        if (file.isObject() && code.isObject()) {
            Set<String> keys = new TreeSet<>();
            file.fieldNames().forEachRemaining(keys::add);
            code.fieldNames().forEachRemaining(keys::add);
            for (String key : keys) {
                String child = at + "/" + key.replace("~", "~0").replace("/", "~1");
                if (!file.has(key)) {
                    out.add(child + ": only in code");
                } else if (!code.has(key)) {
                    out.add(child + ": only in the file");
                } else {
                    diff(child, file.get(key), code.get(key), out);
                }
            }
        } else if (file.isArray() && code.isArray()) {
            Iterator<JsonNode> a = file.elements();
            Iterator<JsonNode> b = code.elements();
            int i = 0;
            while (a.hasNext() && b.hasNext()) {
                diff(at + "/" + i++, a.next(), b.next(), out);
            }
            if (file.size() != code.size()) {
                out.add(at + ": " + file.size() + " items (file) vs " + code.size() + " (code)");
            }
        } else if (!sameValue(file, code)) {
            out.add(at + ": " + file + " (file) vs " + code + " (code)");
        }
    }

    /** YAML reads numbers and booleans as the JSON parser does; a quoted YAML scalar may still equal a JSON string. */
    private static boolean sameValue(JsonNode a, JsonNode b) {
        if (a.equals(b)) {
            return true;
        }
        if (a.isNumber() && b.isNumber()) {
            return a.decimalValue().compareTo(b.decimalValue()) == 0;
        }
        return a.isValueNode() && b.isValueNode() && !(a instanceof TextNode) == !(b instanceof TextNode)
                && a.asText().equals(b.asText());
    }
}
