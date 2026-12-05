package com.omar.voxa.user;

import com.omar.voxa.common.error.TokenInvalidException;
import com.omar.voxa.common.error.TokenKind;
import java.util.UUID;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class UserService {

    private final UserRepository userRepository;

    public UserService(UserRepository userRepository) {
        this.userRepository = userRepository;
    }

    /**
     * The user behind a valid access token. A signed token for a user that no longer exists is treated as
     * an invalid token, so the client logs out instead of retrying.
     */
    @Transactional(readOnly = true)
    public UserResponse getCurrentUser(UUID userId) {
        return userRepository.findById(userId)
                .map(UserResponse::from)
                .orElseThrow(() -> new TokenInvalidException(TokenKind.ACCESS));
    }
}
