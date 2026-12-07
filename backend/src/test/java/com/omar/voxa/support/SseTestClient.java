package com.omar.voxa.support;

import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.Socket;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpHeaders;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.ArrayList;
import java.util.List;

/**
 * A minimal Server-Sent Events reader over real HTTP for the stream tests: the JDK client for whole streams, a raw
 * socket for a client that disconnects mid-stream. Parses per the SSE spec: {@code event:} / {@code data:} lines,
 * one optional space after the colon, {@code :} comments, a blank line dispatches.
 */
public final class SseTestClient {

    public record Event(String name, String data) {
    }

    public record Reply(int status, HttpHeaders headers, String raw, List<Event> events, List<String> comments) {

        public List<String> names() {
            return events.stream().map(Event::name).toList();
        }

        public Event last() {
            return events.get(events.size() - 1);
        }
    }

    private final HttpClient http = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(5)).build();
    private final int port;

    public SseTestClient(int port) {
        this.port = port;
    }

    public Reply post(String path, String json, String token) throws IOException, InterruptedException {
        return post(path, json, token, "text/event-stream");
    }

    public Reply post(String path, String json, String token, String accept) throws IOException, InterruptedException {
        HttpRequest.Builder request = HttpRequest.newBuilder(URI.create("http://localhost:" + port + path))
                .timeout(Duration.ofSeconds(30))
                .header("Content-Type", "application/json")
                .header("Accept", accept)
                .header("Accept-Encoding", "gzip")
                .POST(HttpRequest.BodyPublishers.ofString(json));
        if (token != null) {
            request.header("Authorization", "Bearer " + token);
        }
        HttpResponse<String> response = http.send(request.build(), HttpResponse.BodyHandlers.ofString());
        List<Event> events = new ArrayList<>();
        List<String> comments = new ArrayList<>();
        parse(response.body(), events, comments);
        return new Reply(response.statusCode(), response.headers(), response.body(), events, comments);
    }

    /**
     * Opens a stream on a raw socket, reads until {@code marker} has arrived, then closes the socket (the client goes
     * away mid-stream).
     *
     * @return what was read before closing
     */
    public String postAndDisconnectAfter(String path, String json, String token, String marker) throws IOException {
        byte[] body = json.getBytes(StandardCharsets.UTF_8);
        try (Socket socket = new Socket("localhost", port)) {
            socket.setSoTimeout(10_000);
            OutputStream out = socket.getOutputStream();
            String head = "POST " + path + " HTTP/1.1\r\nHost: localhost:" + port + "\r\n"
                    + "Authorization: Bearer " + token + "\r\nContent-Type: application/json\r\n"
                    + "Accept: text/event-stream\r\nContent-Length: " + body.length + "\r\n\r\n";
            out.write(head.getBytes(StandardCharsets.US_ASCII));
            out.write(body);
            out.flush();
            InputStream in = socket.getInputStream();
            StringBuilder read = new StringBuilder();
            byte[] buffer = new byte[1024];
            while (!read.toString().contains(marker)) {
                int n = in.read(buffer);
                if (n < 0) {
                    break;
                }
                read.append(new String(buffer, 0, n, StandardCharsets.UTF_8));
            }
            return read.toString();
        }
    }

    static void parse(String body, List<Event> events, List<String> comments) {
        String name = null;
        StringBuilder data = null;
        for (String line : body.split("\r\n|\r|\n", -1)) {
            if (line.isEmpty()) {
                if (data != null) {
                    events.add(new Event(name == null ? "message" : name, data.toString()));
                }
                name = null;
                data = null;
            } else if (line.startsWith(":")) {
                comments.add(line.substring(1));
            } else {
                int colon = line.indexOf(':');
                String field = colon < 0 ? line : line.substring(0, colon);
                String value = colon < 0 ? "" : line.substring(colon + 1);
                if (value.startsWith(" ")) {
                    value = value.substring(1);
                }
                if (field.equals("event")) {
                    name = value;
                } else if (field.equals("data")) {
                    data = data == null ? new StringBuilder(value) : data.append('\n').append(value);
                }
            }
        }
    }
}
