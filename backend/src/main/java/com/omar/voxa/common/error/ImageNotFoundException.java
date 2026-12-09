package com.omar.voxa.common.error;

/**
 * The image does not exist, the id is malformed, it belongs to another user, or its file is gone. Every case is the
 * same 404, so the API never confirms that someone else's image exists. The id is not part of the message.
 */
public class ImageNotFoundException extends ApiException {

    public ImageNotFoundException() {
        super(ErrorCode.IMAGE_NOT_FOUND);
    }
}
