package com.omar.voxa.support;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import com.omar.voxa.usage.InFlightLimits;
import com.omar.voxa.usage.UsageCounterRepository;
import com.omar.voxa.usage.UsageLimitsProperties;
import com.omar.voxa.usage.UsageService;
import java.time.Clock;

/** Real usage services over a stub repository for unit tests that are not about limits. */
public final class UsageFakes {

    public static final UsageLimitsProperties DEFAULT_LIMITS = new UsageLimitsProperties(30, 5, 1, 30);

    private UsageFakes() {
    }

    /** Every reserve succeeds. */
    public static UsageService allowing() {
        UsageCounterRepository repository = mock(UsageCounterRepository.class);
        when(repository.reserve(any(), any(), any(), anyInt())).thenReturn(true);
        return new UsageService(repository, DEFAULT_LIMITS, Clock.systemUTC());
    }

    public static InFlightLimits inFlight() {
        return new InFlightLimits(2, DEFAULT_LIMITS);
    }
}
