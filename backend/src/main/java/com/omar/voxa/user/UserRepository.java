package com.omar.voxa.user;

import java.util.Optional;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface UserRepository extends JpaRepository<User, UUID> {

    /** {@code email} must already be normalized; {@code lower(email)} lets ux_users_email_lower serve the lookup. */
    @Query("select u from User u where lower(u.email) = :email")
    Optional<User> findByLowerEmail(@Param("email") String email);

    @Query("select count(u) > 0 from User u where lower(u.email) = :email")
    boolean existsByLowerEmail(@Param("email") String email);
}
