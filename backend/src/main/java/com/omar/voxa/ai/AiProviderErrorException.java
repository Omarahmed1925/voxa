package com.omar.voxa.ai;

import com.omar.voxa.common.error.ErrorCode;

/**
 * Any other provider failure: upstream 4xx/5xx after the retry, timeout, blocked or empty answer, not configured.
 * {@code reason} is a fixed internal label for logs (never upstream text), not sent to clients.
 */
public final class AiProviderErrorException extends AiProviderException {

    private final String reason;

    public AiProviderErrorException(String reason) {
        super(ErrorCode.AI_PROVIDER_ERROR);
        this.reason = reason;
    }

    public String reason() {
        return reason;
    }
}
