package com.omar.voxa.common.error;

/**
 * The conversation does not exist <em>or</em> belongs to another user. Both cases are the same 404, so the API
 * never confirms that someone else's id exists. The id is not part of the message.
 */
public class ConversationNotFoundException extends ApiException {

    public ConversationNotFoundException() {
        super(ErrorCode.CONVERSATION_NOT_FOUND);
    }
}
