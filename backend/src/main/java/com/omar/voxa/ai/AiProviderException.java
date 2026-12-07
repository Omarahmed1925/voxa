package com.omar.voxa.ai;

import com.omar.voxa.common.error.ApiException;
import com.omar.voxa.common.error.ErrorCode;

/**
 * An AI provider failure. The message is the error code only: never the prompt, the reply, the upstream body
 * or the key.
 */
public abstract sealed class AiProviderException extends ApiException
        permits AiProviderBusyException, AiProviderErrorException {

    protected AiProviderException(ErrorCode errorCode) {
        super(errorCode);
    }
}
