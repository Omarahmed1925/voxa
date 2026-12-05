package com.omar.voxa.common.error;

public class TokenInvalidException extends ApiException {

    public TokenInvalidException(TokenKind kind) {
        super(ErrorCode.TOKEN_INVALID, kind.invalidDescription());
    }
}
