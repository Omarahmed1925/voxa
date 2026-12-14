package com.omar.voxa.report;

import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.boot.context.properties.bind.DefaultValue;
import org.springframework.validation.annotation.Validated;

/**
 * {@code voxa.reports.*}.
 *
 * @param maxPerHour new reports one user may file within one hour (repeats of an earlier report are free); beyond it
 *                   429 RATE_LIMITED with Retry-After
 */
@Validated
@ConfigurationProperties("voxa.reports")
public record ReportProperties(@DefaultValue("20") @Min(1) @Max(10_000) int maxPerHour) {
}
