package com.omar.voxa.common.error;

/** 403 AI_CONSENT_REQUIRED: an AI endpoint was called before the user agreed to the current consent version. */
public class AiConsentRequiredException extends ApiException {

    public AiConsentRequiredException() {
        super(ErrorCode.AI_CONSENT_REQUIRED);
    }
}
