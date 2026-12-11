# SolarWinds APM Ruby Configuration Guide

This guide covers all configuration options for the SolarWinds APM Ruby gem, an OpenTelemetry-based distribution that provides automatic instrumentation and observability features for Ruby applications.

## Quick Start

To get started quickly, you only need to set your service key:

```bash
export SW_APM_SERVICE_KEY=<your-api-token>:<your-service-name>
```

By default, all applicable instrumentations are enabled and the gem works out-of-the-box with sensible defaults.

### Minimal Example

```ruby
# Set the service key (required)
ENV['SW_APM_SERVICE_KEY'] = 'your-api-token:my-ruby-app'

# Require the gem (typically done automatically by Bundler)
require 'solarwinds_apm'

# Your application code here
```

## Configuration Precedence

Configuration can be set in multiple ways with the following precedence order (highest to lowest):

1. **Environment Variables** - Highest priority
2. **Programmatic Configuration** - Set in Ruby code
3. **Configuration Files** - YAML file, or Rails initializer
4. **Default Values** - Built-in defaults

## Environment Variables

Environment variables are the most flexible way to configure the SolarWinds APM gem, especially in containerized or cloud environments. All SolarWinds APM-specific settings are prefixed with `SW_APM_`. Standard [OpenTelemetry environment variables](https://opentelemetry.io/docs/specs/otel/configuration/sdk-environment-variables/) are also supported where applicable.

**Required Configuration**

| Variable | Description | Example |
|----------|-------------|---------|
| `SW_APM_SERVICE_KEY` | API token and service name (required) | `your-token:my-service` |

**Common Configuration**

| Variable | Description | Default | Example |
|----------|-------------|---------|---------|
| `SW_APM_ENABLED` | Enable/disable the entire library | `true` | `false` |
| `SW_APM_DEBUG_LEVEL` | Logging verbosity (-1 to 6) | `3` | `5` |
| `SW_APM_COLLECTOR` | Collector endpoint override | `apm.collector.na-01.cloud.solarwinds.com:443` | `apm.collector.eu-01.cloud.solarwinds.com:443` |

For more configuration options see [Configuration Reference](#configuration-reference).

### OpenTelemetry Integration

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

By default the service name portion of the service key is used, e.g. `my-service` if the service key is `SW_APM_SERVICE_KEY=api-token:my-service`. If the `OTEL_SERVICE_NAME` or `OTEL_RESOURCE_ATTRIBUTES` environment variable is used to specify a service name, it will take precedence over the default. The precedence is as follows:

`OTEL_SERVICE_NAME` > `OTEL_RESOURCE_ATTRIBUTES` > `SW_APM_SERVICE_KEY` > `SolarWindsAPM::Config[:service_key]`

Service key format:

```bash
export SW_APM_SERVICE_KEY=<api-token>:<service-name>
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

For advanced use cases, you can configure OpenTelemetry instrumentation libraries programmatically using the `SolarWindsAPM::OTelConfig.initialize_with_config` block.

### Prerequisites

> [!IMPORTANT]
> Programmatic configuration requires disabling auto-configuration:

```bash
export SW_APM_AUTO_CONFIGURE=false
```

### Basic Example

Below is an example that disables Dalli instrumentation and sets the Rack instrumentation to capture certain headers as Span attributes:

```ruby
# note auto-configure must be disabled, e.g. export SW_APM_AUTO_CONFIGURE=false
require 'solarwinds_apm'
SolarWindsAPM::OTelConfig.initialize_with_config do |config|
  config["OpenTelemetry::Instrumentation::Dalli"] = {:enabled => false}
  config["OpenTelemetry::Instrumentation::Rack"]  = {:allowed_request_headers => ['header1', 'header2']}
end
```

Advanced Configuration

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

## Configuration Files

There are two kinds of configuration files:

- The file set by `SW_APM_CONFIG_RUBY` is a YAML file with the `.yaml` or `.yml` extension, see [YAML Configuration File](#yaml-configuration-file).
- The Rails initializer is Ruby code that sets key/values in the hash exposed by `SolarWindsAPM::Config`. The bundled [Rails generator template file](https://github.com/solarwinds/apm-ruby/blob/main/lib/rails/generators/solarwinds_apm/templates/solarwinds_apm_initializer.rb) serves as an example of the supported values, see also the [Configuration Reference](#configuration-reference) section.

### How to install the file

#### Rails Applications

For Rails applications, use the built-in generator to create a configuration file:

```bash
bundle exec rails generate solarwinds_apm:install
```

This creates `config/initializers/solarwinds_apm.rb` with documented configuration options. To use a YAML file instead, set `SW_APM_CONFIG_RUBY` to its absolute path (see [Config File Selection](#config-file-selection)).

> [!WARNING]
> Rails always runs `config/initializers/solarwinds_apm.rb` during boot, after the YAML file is loaded, and the values it sets replace the ones from that file. Remove the initializer when you use a YAML file.

#### Non-Rails Applications

Create the configuration file anywhere (for example `/etc/solarwinds_apm/config.yaml`) and set `SW_APM_CONFIG_RUBY` to its **absolute** path:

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

> [!NOTE]
> Starting with version 8.0.0, the configuration file is no longer auto-discovered; a warning is logged for the deprecated behavior where `solarwinds_apm_config.rb` was loaded from the current working directory.

### YAML Configuration File

The file can be an [OpenTelemetry declarative configuration](https://github.com/open-telemetry/opentelemetry-configuration) file, but APM Ruby only uses the settings below. Each maps to a `SolarWindsAPM::Config` key or an environment variable that APM Ruby already supports. Everything else in the file is ignored, including other OpenTelemetry settings such as `disabled`, `resource`, `propagator`, exporters, or `proxy`:

```yaml
tracer_provider:
  sampler:
    swo_http:
      service_key: ${SW_APM_SERVICE_KEY}
      collector: "apm.collector.na-01.cloud.solarwinds.com"
      tracing_enabled: true
      trigger_tracing_enabled: true
      transaction_settings:
        - tracing: "disabled"
          regex: "/.*health.*/"
distribution:
  solarwinds:
    logging:
      level: info
instrumentation/development:
  ruby:
    swo_db:
      sql_tag: true
    swo_logger:
      log_traceId: true
```

Each setting corresponds to a key or environment variable in the [Configuration Reference](#configuration-reference). The sample file [examples/solarwinds_apm.yaml](examples/solarwinds_apm.yaml) contains every setting with its default value and a description.

> [!WARNING]
> Don't write the actual service key (API token) in the YAML file. The file is often committed to source control, copied into images, or readable by other users. Reference an environment variable instead, e.g. `service_key: ${SW_APM_SERVICE_KEY}`, and keep the key in a secret store or the deployment environment.

Settings under `tracer_provider.sampler.swo_http`:

| YAML Setting | Equivalent | Values |
| ------------ | ---------- | ------ |
| `service_key` | `:service_key` | `token:service_name` |
| `collector` | `SW_APM_COLLECTOR` | Collector host, optionally with a port |
| `tracing_enabled` | `:tracing_mode` | `true` or `false` |
| `trigger_tracing_enabled` | `:trigger_tracing_mode` | `true` or `false` |
| `transaction_settings` | `:transaction_settings` | List of `regex` and `tracing` (`enabled` or `disabled`), see [Transaction Filtering](#transaction-filtering) |

Other settings:

| YAML Setting | Equivalent | Values |
| ------------ | ---------- | ------ |
| `distribution.solarwinds.logging.level` | `:debug_level` | `fatal` (0), `error` (1), `warn` (2), `info` (3) or `debug` (4) |
| `instrumentation/development.ruby.swo_db.sql_tag` | `:tag_sql` | `true` or `false` |
| `instrumentation/development.ruby.swo_logger.log_traceId` | `:log_traceId` | `true` (same as `traced`), `false` (same as `never`), `never`, `sampled`, `traced` or `always` |

#### Environment Variable Substitution

Values in the YAML file can reference environment variables, following the [OpenTelemetry configuration data model](https://github.com/open-telemetry/opentelemetry-specification/blob/main/specification/configuration/data-model.md#environment-variable-substitution):

```yaml
tracer_provider:
  sampler:
    swo_http:
      service_key: ${SW_APM_SERVICE_KEY}
      collector: ${env:COLLECTOR_HOST:-apm.collector.na-01.cloud.solarwinds.com}
      tracing_enabled: ${TRACING_ENABLED:-true}
distribution:
  solarwinds:
    logging:
      level: ${LOG_LEVEL:-info}
```

> [!TIP]
> Write references in block style, as in the example above. In flow style (`{ ... }` or `[ ... ]`), the `}` of an unquoted reference ends the collection and the file fails to load. Quote the reference instead, e.g. `{ level: "${LOG_LEVEL:-info}" }`, keeping in mind that quoted values are strings.

References are expanded in the whole file, but only the [supported settings](#yaml-configuration-file) are used. For example, `disabled: ${OTEL_SDK_DISABLED:-false}` is expanded but has no effect, use `SW_APM_ENABLED` to disable APM Ruby.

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

> [!IMPORTANT]
> `SW_APM_CONFIG_RUBY` only accepts a YAML file with the `.yaml` or `.yml` extension. If it is set to any other file, such as a Ruby or JSON file, a warning is logged and no configuration is applied.

### Config File Selection

At most one configuration file is loaded:

1. If `SW_APM_CONFIG_RUBY` is set, only that file is used. It must be an absolute path to a file. A relative path, a directory, or a missing file means no configuration file is loaded, and APM Ruby doesn't fall back to the Rails initializer.
2. Otherwise, for Rails applications only, APM Ruby loads `config/initializers/solarwinds_apm.rb` from the Rails application root. The root is `Rails.root` when it's available, or the directory of the absolute `BUNDLE_GEMFILE` set by the Rails `config/boot.rb`. The current working directory is never searched.

### Config File Security

The config file controls where data is sent and may contain the service key. On POSIX systems (Linux, macOS), APM Ruby resolves symlinks in the path set by `SW_APM_CONFIG_RUBY`, then refuses to load the file, and logs a warning naming the reason, if:

- the file is world-writable, or
- any directory in the resolved path, up to `/`, is world-writable without the sticky bit.

> [!NOTE]
> File permissions are only checked on POSIX systems, and do not apply to the Rails initializer `config/initializers/solarwinds_apm.rb`.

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

The same settings in a [YAML configuration file](#yaml-configuration-file):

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

It can also be enabled with `sql_tag` in a [YAML configuration file](#yaml-configuration-file).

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

Or set `log_traceId` in a [YAML configuration file](#yaml-configuration-file).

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

The config file keys below are used in Ruby code, such as the Rails initializer. For the corresponding YAML settings, see [YAML Configuration File](#yaml-configuration-file).

| Environment Variable | Config File Key | Description | Default |
| -------------------- | --------------- | ----------- | ------- |
| `SW_APM_AUTO_CONFIGURE` | N/A  | By default the library is configured to work out-of-the-box with all automatic instrumentation libraries enabled. Set this to `false` to custom initialize the library with configuration options for instrumentation, see [Programmatic Configuration](#programmatic-configuration) for details. | `true` |
| `SW_APM_COLLECTOR` | N/A | Override the default collector endpoint to which the library connects and exports data. It should be defined using the format host:port. | `apm.collector.na-01.cloud.solarwinds.com:443` |
| `SW_APM_CONFIG_RUBY` | N/A | Absolute path of the [YAML configuration file](#yaml-configuration-file) (`.yaml` or `.yml`). Required to load a configuration file in non-Rails applications. Relative paths and directories are rejected. When set, the Rails initializer location is not searched. | None |
| `SW_APM_DEBUG_LEVEL` | `:debug_level` | Set the library's logging level, valid values are -1 through 6 (least to most verbose). <br> Setting -1 disables logging from the library. | 3 |
| `SW_APM_ENABLED` | N/A | Enable/disable the library, setting `false` is an alternative to uninstalling `solarwinds_apm` since it will prevent the library from loading. | `true` |
| `SW_APM_SERVICE_KEY` | `:service_key` | API token and service name in the form of `token:service_name`, **required**. | None |
| `SW_APM_TAG_SQL` | `:tag_sql` | Enable/disable injecting trace context into supported SQL statements. Set to boolean true or (or string `true` in env var) to enable, see [Tag Query with Trace Context](#sql-query-tagging) for details.| `false` |
| `SW_APM_TRIGGER_TRACING_MODE` | `:trigger_tracing_mode` | Enable/disable trigger tracing for the service.  Setting to `disabled` may impact DEM visibility into the service. | `enabled` |
| `SW_APM_LAMBDA_PRELOAD_DEPS` | N/A | This option only takes effect in the AWS Lambda runtime. Set to `false` to disable the attempt to preload function dependencies and install instrumentations. | `true` |
| `SW_APM_TRANSACTION_NAME` | N/A | Customize the transaction name for all traces, typically used to target specific instrumented lambda functions. _Precedence order_: custom SDK > `SW_APM_TRANSACTION_NAME` > automatic naming | None |
| N/A | `:log_traceId` | Configure the insertion of trace context into application logs, setting `:traced` would include the available context fields such as trace_id, span_id into log messages. | `:never` |
| N/A | `:tracing_mode` | Enable/disable the tracing mode for this service, setting `:disabled` would suppress all trace spans and metrics. | `:enabled` |
| N/A | `:transaction_settings` | Configure tracing mode per transaction, aka transaction filtering. See [Transaction Filtering](#transaction-filtering) for details.| None |

### Debug Levels

| Level | Description |
|-------|-------------|
| `-1` | Logging disabled |
| `0` | Fatal errors only |
| `1` | Errors |
| `2` | Warnings |
| `3` | Info (default) |
| `4` | Debug |
| `5` | Verbose |
| `6` | Maximum verbosity |

## Troubleshooting

### Log Analysis

Enable debug logging and look for:

- Service key validation
- Collector connection status
- Instrumentation loading
- Span creation and export

```bash
# Enable detailed logging
export SW_APM_DEBUG_LEVEL=5
# Or use otel debug level
export OTEL_LOG_LEVEL=debug
```

For additional help, see the [SolarWinds documentation](https://documentation.solarwinds.com/en/success_center/observability/content/configure/services/ruby/install.htm) or contact support.
