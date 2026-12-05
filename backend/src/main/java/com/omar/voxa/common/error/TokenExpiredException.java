package com.omar.voxa.common.error;

public class TokenExpiredException extends ApiException {

    public TokenExpiredException(TokenKind kind) {
        super(ErrorCode.TOKEN_EXPIRED, kind.expiredDescription());
    }
}
