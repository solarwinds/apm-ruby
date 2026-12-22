# SolarWinds APM Ruby Configuration Guide

This guide covers all configuration options for the SolarWinds APM Ruby gem, an OpenTelemetry-based distribution that provides automatic instrumentation and observability features for Ruby applications.

## Quick Start

To get started quickly, you only need to set your service key and service name:

```bash
export SW_APM_SERVICE_KEY=<your-api-token>
export OTEL_SERVICE_NAME=<your-service-name>
```

By default, all applicable instrumentations are enabled and the gem works out-of-the-box with sensible defaults.

### Minimal Example

```ruby
# Set the service key (required) and service name
ENV['SW_APM_SERVICE_KEY'] = 'your-api-token'
ENV['OTEL_SERVICE_NAME'] = 'my-ruby-app'

# Require the gem (typically done automatically by Bundler)
require 'solarwinds_apm'

# Your application code here
```

## Configuration Precedence

Configuration can be set in multiple ways with the following precedence order (highest to lowest):

1. **Environment Variables** - Highest priority, for the settings that have one (see the [Configuration Reference](#configuration-reference))
2. **Programmatic Configuration** - Configure OpenTelemetry instrumentations in Ruby code
3. **Configuration File** - The YAML file set by `SW_APM_CONFIG_RUBY`
4. **Default Values** - Built-in defaults, applied only when a setting isn't set by any of the above

## Environment Variables

Environment variables are the most flexible way to configure the SolarWinds APM gem, especially in containerized or cloud environments. All SolarWinds APM-specific settings are prefixed with `SW_APM_`. Standard [OpenTelemetry environment variables](https://opentelemetry.io/docs/specs/otel/configuration/sdk-environment-variables/) are also supported where applicable.

**Required Configuration**

| Variable | Description | Example |
|----------|-------------|---------|
| `SW_APM_SERVICE_KEY` | API token (required) | `your-token` |

**Common Configuration**

| Variable | Description | Default | Example |
|----------|-------------|---------|---------|
| `SW_APM_ENABLED` | Enable/disable the entire library | `true` | `false` |
| `SW_APM_COLLECTOR` | Collector endpoint override | `apm.collector.na-01.cloud.solarwinds.com:443` | `apm.collector.eu-01.cloud.solarwinds.com:443` |

For more configuration options see [Configuration Reference](#configuration-reference).

### OpenTelemetry Integration

#### Log Level

> [!IMPORTANT]
> Starting with version 8.0.0, the `SW_APM_DEBUG_LEVEL` environment variable (`:debug_level` config key) is no longer supported. Use the `OTEL_LOG_LEVEL` environment variable or the YAML `log_level` property instead.

`OTEL_LOG_LEVEL` sets the log level for both the OpenTelemetry SDK and SolarWinds APM Ruby. Supported values are `debug`, `info`, `warn`, `error`, and `fatal` (default: `info`). The YAML `log_level` property provides the same setting; a non-empty `OTEL_LOG_LEVEL` takes precedence. Invalid values produce a warning and use `info`.

Custom OpenTelemetry loggers must support `level=` for this setting to control their level.

#### Exporters

This gem uses the OTLP exporter by default. You can configure additional exporters for debugging or multi-backend scenarios:

```bash
export OTEL_TRACES_EXPORTER=console          # Console Exporter (for debugging)
export OTEL_TRACES_EXPORTER=otlp,console     # Multiple Exporters
export OTEL_TRACES_EXPORTER=jaeger           # Third-party Exporters (e.g. jaeger, add gem opentelemetry-exporter-jaeger before solarwinds_apm)
```

The API token from `SW_APM_SERVICE_KEY` is automatically added as an `authorization` header only for a SolarWinds Observability OTLP endpoint (`https://otel.collector.*.*.solarwinds.com`) and when neither the general OTLP headers variable nor that signal's headers variable has a non-empty value. It is automatically added to the signal-specific variable (e.g. `OTEL_EXPORTER_OTLP_TRACES_HEADERS`), never to `OTEL_EXPORTER_OTLP_HEADERS`.

To route telemetry from an OTel Collector in your environment to SolarWinds Observability, please configure the API token in your OTelCol's exporter.

#### Service Name

Set the service name with the `OTEL_SERVICE_NAME` or `OTEL_RESOURCE_ATTRIBUTES` (`service.name`) environment variable. If neither is set, the deprecated service name component of the service key is used, e.g. `my-service` if the service key is `SW_APM_SERVICE_KEY=api-token:my-service`; if there is none, the service name is `unknown_service` and a warning is logged. The precedence is as follows:

`service.name` in the in-code `RESOURCE_ATTRIBUTES` of `SolarWindsAPM::OTelConfig.initialize_with_config` > `OTEL_SERVICE_NAME` > `OTEL_RESOURCE_ATTRIBUTES` > `SW_APM_SERVICE_KEY` > `SolarWindsAPM::Config[:service_key]`

Empty or blank values are skipped. The resolved name is normalized: it is lowercased, characters other than `a-z`, `0-9`, `.`, `:`, `_` and `-` are removed, and it is cut to 255 characters. For example, `My Payments` becomes `mypayments`. The normalized name is used for exported telemetry, for sampling settings and for log correlation, and it is written back to `OTEL_SERVICE_NAME`.

> [!WARNING]
> Setting the service name in `SW_APM_SERVICE_KEY` (`<api-token>:<service-name>`) is deprecated and a warning is logged when it is used. It is still honored, but will be removed in a future release. Set `OTEL_SERVICE_NAME` or `service.name` in `OTEL_RESOURCE_ATTRIBUTES` instead.

The final resolved service name is always logged at the default (`info`) log level during initialization.

Service key format:

```bash
export SW_APM_SERVICE_KEY=<api-token>
```

Override with OpenTelemetry variables:

```bash
# Service name will be 'production-api', not 'my-service'
export SW_APM_SERVICE_KEY=<api-token>:my-service
export OTEL_SERVICE_NAME=production-api
```

Resource attributes:

```bash
export OTEL_RESOURCE_ATTRIBUTES=service.name=production-api,service.version=1.2.3
```

#### Instrumentation Control

Fine-tune individual instrumentation libraries using OpenTelemetry environment variables:

Disable specific instrumentation:

```bash
export OTEL_RUBY_INSTRUMENTATION_SINATRA_ENABLED=false
export OTEL_RUBY_INSTRUMENTATION_REDIS_ENABLED=false
```

Configure instrumentation options:

```bash
# Include full SQL statements (disable obfuscation)
export OTEL_RUBY_INSTRUMENTATION_MYSQL2_CONFIG_OPTS='db_statement=include;'

# Configure HTTP instrumentation
export OTEL_RUBY_INSTRUMENTATION_NET_HTTP_CONFIG_OPTS='untraced_hosts=localhost,internal.service;'
```

Set inside file through ENV hash:

```ruby
# Set before requiring solarwinds_apm
ENV['OTEL_RUBY_INSTRUMENTATION_MYSQL2_CONFIG_OPTS'] = 'db_statement=include;'
ENV['OTEL_RUBY_INSTRUMENTATION_NET_HTTP_CONFIG_OPTS'] = 'untraced_hosts=localhost,internal.service;'
```

See the [OpenTelemetry Ruby instrumentation documentation](https://opentelemetry.io/docs/languages/ruby/libraries/) for all available options.

#### Exporting Application Logs

The [Logger instrumentation](https://github.com/open-telemetry/opentelemetry-ruby-contrib/tree/main/instrumentation/logger) is a log appender for the Ruby `logger` that bridges messages into OTel log record format for export. By default this instrumentation is disabled; it can be enabled by setting the environment variable `OTEL_RUBY_INSTRUMENTATION_LOGGER_ENABLED=true`.

## Programmatic Configuration

OpenTelemetry instrumentation libraries can also be programmatically configured using the `SolarWindsAPM::OTelConfig.initialize_with_config` block.

> [!IMPORTANT]
> Programmatic configuration requires disabling auto-configuration: `export SW_APM_AUTO_CONFIGURE=false`

Below is an example that sets the service key and disables auto-configuration via environment variables, then programmatically disables Dalli instrumentation and sets the Rack instrumentation to capture certain headers as Span attributes:

```bash
export SW_APM_AUTO_CONFIGURE=false
export SW_APM_SERVICE_KEY='<api-token>'
export OTEL_SERVICE_NAME='<service-name>'
```

```ruby
require 'solarwinds_apm'
SolarWindsAPM::OTelConfig.initialize_with_config do |config|
  config["OpenTelemetry::Instrumentation::Dalli"] = {:enabled => false}
  config["OpenTelemetry::Instrumentation::Rack"]  = {:allowed_request_headers => ['header1', 'header2']}
end
```

An example of more advanced instrumentation configuration:

```ruby
SolarWindsAPM::OTelConfig.initialize_with_config do |config|
  # HTTP client configuration
  config["OpenTelemetry::Instrumentation::Net::HTTP"] = {
    untraced_hosts: ['localhost', 'internal.service.com'],
    untraced_requests: ->(uri, req) { uri.path == '/health' }
  }

  # Rails configuration
  config["OpenTelemetry::Instrumentation::Rails"] = {
    enable_recognize_route: true,
    enable_dependency_tracking: true
  }

  # Redis configuration
  config["OpenTelemetry::Instrumentation::Redis"] = {
    peer_service: 'redis-cluster',
    db_statement_serializer: ->(stmt) { stmt.truncate(100) }
  }
end
```

> [!NOTE]
> Consult individual [instrumentation README files](https://github.com/open-telemetry/opentelemetry-ruby-contrib/tree/main/instrumentation) for complete configuration options.

## Configuration File

> [!IMPORTANT]
> Starting with version 8.0.0, the configuration file is no longer auto-discovered, and support for any programmatic setting in a Rails initializer (including the one created by `rails generate solarwinds_apm:install`) has been removed. Use environment variables or `SW_APM_CONFIG_RUBY` instead.

The configuration file is a YAML file with the `.yaml` or `.yml` extension. Create it anywhere (for example `/etc/solarwinds_apm/config.yaml`), ensure the file and its parent directories are not world-writable, and set `SW_APM_CONFIG_RUBY` to its **absolute** path. This applies to all applications, including Rails:

```yaml
# /etc/solarwinds_apm/config.yaml
tracer_provider:
  sampler:
    swo_http:
      service_key: ${SW_APM_SERVICE_KEY}
```

```bash
export SW_APM_CONFIG_RUBY=/etc/solarwinds_apm/config.yaml
```

The YAML structure is based on [OpenTelemetry declarative configuration](https://github.com/open-telemetry/opentelemetry-configuration) to set the foundation for adoption. For now, APM Ruby only uses the YAML paths listed in the [Configuration Reference](#configuration-reference) and `log_level` described under [OpenTelemetry Integration](#opentelemetry-integration); everything else is ignored. The sample file [examples/solarwinds_apm.yaml](examples/solarwinds_apm.yaml) provides additional examples.

### Environment Variable Substitution

Values in the YAML file can reference environment variables, following the [OpenTelemetry configuration data model](https://github.com/open-telemetry/opentelemetry-specification/blob/main/specification/configuration/data-model.md#environment-variable-substitution):

```yaml
log_level: ${LOG_LEVEL:-info}
tracer_provider:
  sampler:
    swo_http:
      service_key: ${SW_APM_SERVICE_KEY}
      collector: ${env:COLLECTOR_HOST:-apm.collector.na-01.cloud.solarwinds.com}
      tracing_enabled: ${TRACING_ENABLED:-true}
```

> [!TIP]
> Write references in block style, as in the example above. In flow style (`{ ... }` or `[ ... ]`), the `}` of an unquoted reference ends the collection and the file fails to load. Quote the reference instead, e.g. `{ level: "${LOG_LEVEL:-info}" }`, keeping in mind that quoted values are strings.

| Reference | Result |
| --------- | ------ |
| `${NAME}` or `${env:NAME}` | Value of the environment variable `NAME`, or an empty value (`null`) if it is not set |
| `${NAME:-default}` | `default` when `NAME` is not set or empty |
| `$$` | A literal `$`, e.g. `$${NAME}` results in `${NAME}` |

- Only values are expanded, mapping keys are not.
- The type of an unquoted value is determined after the expansion, e.g. `${TRACING_ENABLED:-true}` is the boolean `true`. Quote the reference to keep it a string, e.g. `"${PORT}"`.
- A setting that expands to an empty value, e.g. `${NAME}` when `NAME` is not set, is not applied, and the setting keeps its default or current value.
- The value of an environment variable is used as-is: it is never parsed as YAML structure, and references inside it are not expanded.
- An invalid reference, e.g. `${NAME:?error}`, is an error: a warning is logged and no configuration from the file is applied.
- Environment variables read by APM Ruby, such as `SW_APM_SERVICE_KEY` or `SW_APM_COLLECTOR`, still take precedence over the file, whether or not the file references them.

### Config File Security

On POSIX systems (Linux, macOS), APM Ruby resolves symlinks in the path set by `SW_APM_CONFIG_RUBY`, then refuses to load the file, and logs a warning naming the reason, if:

- the file is world-writable, or
- any directory in the resolved path, up to `/`, is world-writable without the sticky bit.

#### Containers (Docker and Kubernetes)

When setting `SW_APM_CONFIG_RUBY` in containers, either copy the configuration file into the image and set safe permissions on it and its parent directories, or, in Kubernetes, mount a ConfigMap key with `subPath` into a non-world-writable directory. For example:

```yaml
spec:
  containers:
    - name: app
      image: my-app:latest
      env:
        - name: SW_APM_CONFIG_RUBY
          value: /etc/solarwinds_apm/config.yaml
      volumeMounts:
        - name: solarwinds-apm-config
          mountPath: /etc/solarwinds_apm/config.yaml
          subPath: config.yaml
  volumes:
    - name: solarwinds-apm-config
      configMap:
        name: solarwinds-apm-config
        defaultMode: 0644
```

The example assumes `/etc/solarwinds_apm` exists in the image and isn’t world-writable. `defaultMode` sets the file’s permissions; `subPath` avoids relying on the ConfigMap volume directory’s permissions.

## Configuration Topics

### Transaction Filtering

Specific transactions can be disabled from tracing (suppressing both spans and metrics) using the `:transaction_settings` configuration. An example that filters out static assets, health check requests, and a background job consumer:

```ruby
SolarWindsAPM::Config[:transaction_settings] = [
  {
    regexp: '\.(css|js|png|jpg|gif|ico|woff2?)$',
    opts: Regexp::IGNORECASE,
    tracing: :disabled
  },
  {
    regexp: '/health|/status|/ping',
    tracing: :disabled
  },
  {
    regexp: 'CONSUMER:.*process',  # Background job patterns
    tracing: :disabled
  }
]
```

The same settings in a [YAML configuration file](#configuration-file):

```yaml
tracer_provider:
  sampler:
    swo_http:
      transaction_settings:
        - regex: '/(?i)\.(css|js|png|jpg|gif|ico|woff2?)$/'
          tracing: disabled
        - regex: '/\/health|\/status|\/ping/'
          tracing: disabled
        - regex: '/CONSUMER:.*process/'  # Background job patterns
          tracing: disabled
```

The slashes enclosing a `regex` value are delimiters and not part of the pattern. There is no equivalent of `opts`, use inline options such as `(?i)` instead.

### SQL Query Tagging

Append trace context to database queries as SQL comments for correlation between traces and database logs.

```bash
export SW_APM_TAG_SQL=true        # Enable SQL tagging
```

It can also be enabled with `sql_tag` in a [YAML configuration file](#configuration-file).

Output:

```sql
-- Before (without tagging)
SELECT * FROM users WHERE id = 1;

-- After (with tagging)
SELECT * FROM users WHERE id = 1; /* traceparent=7435a9fe510ae4533414d425dadf4e18-49e60702469db05f-01 */
```

Supported Operations:

- **MySQL2**: `query` operations
- **PostgreSQL**: the "[exec-ish](https://github.com/solarwinds/apm-ruby/blob/main/lib/solarwinds_apm/patch/tag_sql/sw_pg_patch.rb#L15)" operations like `exec` and `query` are supported.

> [!NOTE]
> Currently does not support prepared statements.

### Log Trace Context Integration

Include trace context in your application logs for better correlation:

```ruby
SolarWindsAPM::Config[:log_traceId] = :traced
```

Or set `log_traceId` in a [YAML configuration file](#configuration-file).

This adds trace and span IDs to log entries when using supported logging frameworks. See also [Exporting Application Logs](#exporting-application-logs) on how to send logs to SolarWinds Observability.

### Background Job Configuration: Resque

When starting the Resque worker, it is necessary to set `RUN_AT_EXIT_HOOKS=1`. For example:

```bash
RUN_AT_EXIT_HOOKS=1 QUEUE=myqueue bundle exec rake resque:work
```

The `RUN_AT_EXIT_HOOKS=1` ensures background processes complete before worker shutdown. This allows the background processes that handle signal (trace, metrics, etc.) transmission to complete their tasks.

### Proxy Configuration

Starting with version 7.0.0, the environment variable `SW_APM_PROXY` and configuration file option `:http_proxy` are deprecated since telemetry is exported with standard OTLP exporters. These exporters use Ruby
's `Net::HTTP`, which supports configuring an [HTTP proxy](https://docs.ruby-lang.org/en/master/Net/HTTP.html#class-Net::HTTPSession-label-Proxy+Server). The examples below set the `http_proxy` environment variable for the Ruby process to configure the proxy:

```bash
# proxy server with no authentication
http_proxy=http://<proxyHost>:<proxyPort> ruby my.app

# proxy server that requires basic authentication
http_proxy=http://<username>:<password>@<proxyHost>:<proxyPort> ruby my.app
```

> [!NOTE]
> Starting with version 7.0.0, `SW_APM_PROXY` is deprecated in favor of standard HTTP proxy environment variables.

### Lambda Configuration

For AWS Lambda deployments:

```bash
# Disable dependency preloading if needed
export SW_APM_LAMBDA_PRELOAD_DEPS=false

# Set custom transaction names
export SW_APM_TRANSACTION_NAME=my-lambda-function
```

## Configuration Reference

This table lists SolarWinds settings. A dash means that the configuration method does not support that setting. The Ruby keys identify settings used in configuration files before version 8.0; they do not imply that Ruby configuration files are supported in version 8.0.

For OpenTelemetry environment variables, see [OpenTelemetry Integration](#opentelemetry-integration). See [Configuration Precedence](#configuration-precedence) for how settings are applied.

| Environment variable | YAML path | Ruby config file key (pre-8.0) | Description / values | Default |
| -------------------- | --------- | ------------------------------ | -------------------- | ------- |
| `SW_APM_AUTO_CONFIGURE` | — | — | Set to `false` to initialize instrumentation manually; see [Programmatic Configuration](#programmatic-configuration). | `true` |
| `SW_APM_COLLECTOR` | `tracer_provider.sampler.swo_http.collector` | — | Collector host, optionally with a port. | `apm.collector.na-01.cloud.solarwinds.com:443` |
| `SW_APM_CONFIG_RUBY` | — | — | Absolute path to a [YAML configuration file](#configuration-file) (`.yaml` or `.yml`). Relative paths and directories are rejected. | None |
| `SW_APM_ENABLED` | — | — | Set to `false` to prevent the library from loading. | `true` |
| `SW_APM_SERVICE_KEY` | `tracer_provider.sampler.swo_http.service_key` | `:service_key` | API token; required. The legacy `token:service_name` format is deprecated. | None |
| `SW_APM_TAG_SQL` | `instrumentation/development.ruby.swo_db.sql_tag` | `:tag_sql` | Enable SQL trace-context tagging: `true` or `false`. See [SQL Query Tagging](#sql-query-tagging). | `false` |
| `SW_APM_TRIGGER_TRACING_MODE` | `tracer_provider.sampler.swo_http.trigger_tracing_enabled` | `:trigger_tracing_mode` | Enable trigger tracing: environment variable `enabled` or `disabled`; YAML `true` or `false`. Disabling it may impact DEM visibility. | `enabled` / `true` |
| `SW_APM_LAMBDA_PRELOAD_DEPS` | — | — | In AWS Lambda, set to `false` to disable dependency preloading and instrumentation installation. | `true` |
| `SW_APM_TRANSACTION_NAME` | — | — | Customize transaction names, typically for Lambda. Precedence: custom SDK > environment variable > automatic naming. | None |
| — | `instrumentation/development.ruby.swo_logger.log_traceId` | `:log_traceId` | Include trace context in application logs: `never`, `sampled`, `traced`, or `always`. YAML `true` means `traced`; `false` means `never`. | `never` |
| — | `tracer_provider.sampler.swo_http.tracing_enabled` | `:tracing_mode` | Enable tracing and metrics: YAML `true` or `false`. | `true` |
| — | `tracer_provider.sampler.swo_http.transaction_settings` | `:transaction_settings` | List of `regex` and `tracing` (`enabled` or `disabled`); see [Transaction Filtering](#transaction-filtering). | None |

## Troubleshooting

### Log Analysis

Enable [debug logging](#log-level) and look for:

- Service key validation
- Collector connection status
- Instrumentation loading
- Span creation and export

```bash
# Enable detailed logging
export OTEL_LOG_LEVEL=debug
```

For additional help, see the [SolarWinds documentation](https://documentation.solarwinds.com/en/success_center/observability/content/configure/services/ruby/install.htm) or contact support.
