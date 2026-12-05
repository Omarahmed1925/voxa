package com.omar.voxa.config;

import javax.sql.DataSource;
import org.springframework.boot.autoconfigure.AbstractDependsOnBeanFactoryPostProcessor;
import org.springframework.boot.context.properties.EnableConfigurationProperties;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

@Configuration(proxyBeanMethods = false)
@EnableConfigurationProperties(DatabaseProperties.class)
public class DatabaseConfig {

    /** Bean name Boot gives a properties class registered with {@code @EnableConfigurationProperties}. */
    static final String DATABASE_PROPERTIES_BEAN = "spring.datasource-" + DatabaseProperties.class.getName();

    /**
     * Makes every DataSource depend on {@link DatabaseProperties}, so the env-var check runs (and fails) before
     * the pool, Flyway or Hibernate try to connect with an unresolved password.
     */
    @Bean
    static DataSourceDependsOnDatabaseProperties dataSourceDependsOnDatabaseProperties() {
        return new DataSourceDependsOnDatabaseProperties();
    }

    static class DataSourceDependsOnDatabaseProperties extends AbstractDependsOnBeanFactoryPostProcessor {

        DataSourceDependsOnDatabaseProperties() {
            super(DataSource.class, DATABASE_PROPERTIES_BEAN);
        }
    }
}
