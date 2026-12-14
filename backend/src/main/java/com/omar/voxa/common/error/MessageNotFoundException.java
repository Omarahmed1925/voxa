package com.omar.voxa.common.error;

/**
 * 404 MESSAGE_NOT_FOUND: no assistant message with this id in the user's conversations. Unknown ids, other users'
 * messages and the user's own (USER role) messages are the same answer, so another user's id is never confirmed.
 */
public class MessageNotFoundException extends ApiException {

    public MessageNotFoundException() {
        super(ErrorCode.MESSAGE_NOT_FOUND);
    }
}
