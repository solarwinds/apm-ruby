# frozen_string_literal: true

# Copyright (c) 2023 SolarWinds, LLC.
# All rights reserved.

require 'minitest_helper'
require 'tmpdir'
require 'fileutils'
require './lib/solarwinds_apm/config'

describe 'Config YAML Test' do
  let(:sampler_yaml) do
    <<~YAML
      tracer_provider:
        sampler:
          swo_http:
            service_key: "token:my-service"
            collector: "apm.collector.eu-01.cloud.solarwinds.com"
            tracing_enabled: false
            trigger_tracing_enabled: false
            transaction_settings:
              - tracing: "enabled"
                regex: "/^.*$/"
              - tracing: "disabled"
                regex: "/.*health.*/"
              - regex: "metrics"
    YAML
  end

  before do
    @env_keys = %w[SW_APM_CONFIG_RUBY SW_APM_COLLECTOR SW_APM_TRIGGER_TRACING_MODE SW_APM_DEBUG_LEVEL OTEL_LOG_LEVEL SW_APM_TAG_SQL
                   SW_APM_SERVICE_KEY TEST_TRACING_ENABLED TEST_UNSET_TRACING]
    @original_env = ENV.to_h.slice(*@env_keys)
    @env_keys.each { |k| ENV.delete(k) }
    @config_keys = %i[service_key tracing_mode trigger_tracing_mode transaction_settings tag_sql log_traceId]
    @original_config = @config_keys.to_h { |k| [k, SolarWindsAPM::Config[k]] }
    @sw_level = SolarWindsAPM.logger.level
    @otel_level = OpenTelemetry.logger.level
    @tmpdir = File.realpath(Dir.mktmpdir('sw_apm_config'))
    SolarWindsAPM::Config[:config_file_marker] = nil
  end

  after do
    @env_keys.each { |k| ENV.delete(k) }
    @original_config.each { |k, v| SolarWindsAPM::Config[k] = v }
    ENV.update(@original_env)
    SolarWindsAPM.logger.level = @sw_level
    OpenTelemetry.logger.level = @otel_level
    FileUtils.rm_rf(@tmpdir)
    SolarWindsAPM::Config[:config_file_marker] = nil
  end

  def capture_logs(level, &test_block)
    messages = []
    SolarWindsAPM.logger.stub(level, ->(message = nil, &block) { messages << (block ? block.call : message) }, &test_block)
    messages
  end

  def load_content(filename, content)
    path = File.join(@tmpdir, filename)
    File.write(path, content)
    File.chmod(0o644, path)
    ENV['SW_APM_CONFIG_RUBY'] = path
    capture_logs(:warn) { SolarWindsAPM::Config.load_config_file }
  end

  it 'accepts enabled and disabled transaction tracing values, defaults empty ones to disabled and ignores others' do
    yaml = <<~YAML
      tracer_provider:
        sampler:
          swo_http:
            transaction_settings:
              - tracing: enabled
                regex: "enabled"
              - tracing: disabled
                regex: "/.*disabled.*/"
              - tracing: ${TEST_UNSET_TRACING}
                regex: "unset"
              - tracing: "${TEST_UNSET_TRACING}"
                regex: "quoted_unset"
              - tracing: null
                regex: "null"
              - tracing: ""
                regex: "empty"
              - regex: "missing"
              - tracing: false
                regex: "boolean"
              - tracing: "false"
                regex: "quoted_boolean"
    YAML

    warnings = load_content('config.yaml', yaml)

    assert_equal [{ tracing: :enabled, regexp: 'enabled' },
                  { tracing: :disabled, regexp: '.*disabled.*' },
                  { tracing: :disabled, regexp: 'unset' },
                  { tracing: :disabled, regexp: 'quoted_unset' },
                  { tracing: :disabled, regexp: 'null' },
                  { tracing: :disabled, regexp: 'empty' },
                  { tracing: :disabled, regexp: 'missing' },
                  { tracing: :false, regexp: 'boolean' }, # rubocop:disable Lint/BooleanSymbol
                  { tracing: :false, regexp: 'quoted_boolean' }], # rubocop:disable Lint/BooleanSymbol
                 SolarWindsAPM::Config[:transaction_settings]
    assert_equal [/enabled/], SolarWindsAPM::Config[:enabled_regexps]
    assert_equal [/.*disabled.*/, /unset/, /quoted_unset/, /null/, /empty/, /missing/], SolarWindsAPM::Config[:disabled_regexps]
    assert_equal([8, 9].map do |position|
      "[SolarWindsAPM::Config/compile_settings] Ignoring transaction_settings rule #{position}: tracing must be enabled/disabled."
    end, warnings)
  end

  it 'maps the swo_http sampler settings of a YAML file' do
    assert_empty load_content('config.yaml', sampler_yaml)

    assert_equal 'token:my-service', SolarWindsAPM::Config[:service_key]
    assert_equal :disabled, SolarWindsAPM::Config[:tracing_mode]
    assert_equal :disabled, SolarWindsAPM::Config[:trigger_tracing_mode]
    assert_equal [{ tracing: :enabled, regexp: '^.*$' },
                  { tracing: :disabled, regexp: '.*health.*' },
                  { tracing: :disabled, regexp: 'metrics' }],
                 SolarWindsAPM::Config[:transaction_settings]
    assert_equal [/^.*$/], SolarWindsAPM::Config[:enabled_regexps]
    assert_equal [/.*health.*/, /metrics/], SolarWindsAPM::Config[:disabled_regexps]
    assert_equal 'apm.collector.eu-01.cloud.solarwinds.com', ENV.fetch('SW_APM_COLLECTOR', nil)
  end

  it 'reports the original YAML positions of invalid transaction settings' do
    warnings = load_content('config.yaml', <<~YAML)
      tracer_provider:
        sampler:
          swo_http:
            transaction_settings:
              -
              - tracing: invalid
                regex: "ignored"
              - not a rule
              - tracing: enabled
                regex: "["
              - tracing: disabled
                regex: "health"
              -
              - tracing: disabled
                regex: "["
    YAML

    assert_equal [{ tracing: :invalid, regexp: 'ignored' },
                  { tracing: :enabled, regexp: '[' },
                  { tracing: :disabled, regexp: 'health' },
                  { tracing: :disabled, regexp: '[' }],
                 SolarWindsAPM::Config[:transaction_settings]
    assert_nil SolarWindsAPM::Config[:enabled_regexps]
    assert_equal [/health/], SolarWindsAPM::Config[:disabled_regexps]
    assert_equal ['[SolarWindsAPM::Config/compile_settings] Ignoring transaction_settings rule 2: tracing must be enabled/disabled.',
                  '[SolarWindsAPM::Config/compile_settings_regexp] Ignoring transaction_settings rule 4: problem compiling its regular expression (RegexpError).',
                  '[SolarWindsAPM::Config/compile_settings_regexp] Ignoring transaction_settings rule 7: problem compiling its regular expression (RegexpError).'], warnings
  end

  it 'keeps the precedence of environment variables' do
    ENV['SW_APM_COLLECTOR'] = 'apm.collector.ap-01.cloud.solarwinds.com:443'
    ENV['SW_APM_TRIGGER_TRACING_MODE'] = 'enabled'

    load_content('config.yaml', sampler_yaml)

    assert_equal 'apm.collector.ap-01.cloud.solarwinds.com:443', ENV.fetch('SW_APM_COLLECTOR')
    assert_equal :enabled, SolarWindsAPM::Config[:trigger_tracing_mode]
  end

  it 'keeps the current values of settings missing from the file' do
    SolarWindsAPM::Config[:tracing_mode] = :disabled

    assert_empty load_content('config.yaml', "tracer_provider:\n  sampler:\n    swo_http:\n      service_key: token:name\n")

    assert_equal 'token:name', SolarWindsAPM::Config[:service_key]
    assert_equal :disabled, SolarWindsAPM::Config[:tracing_mode]
    assert_nil ENV.fetch('SW_APM_COLLECTOR', nil)
  end

  it 'maps the logging level' do
    assert_empty load_content('config.yaml', 'log_level: warn')

    assert_equal Logger::WARN, SolarWindsAPM.logger.level
    assert_equal Logger::WARN, OpenTelemetry.logger.level
  end

  it 'maps every logging level name' do
    { 'fatal' => Logger::FATAL, 'error' => Logger::ERROR, 'warn' => Logger::WARN,
      'info' => Logger::INFO, 'DEBUG' => Logger::DEBUG }.each do |level, expected|
      assert_empty load_content('config.yaml', "log_level: #{level}")
      assert_equal expected, SolarWindsAPM.logger.level
      assert_equal expected, OpenTelemetry.logger.level
    end
  end

  it 'warns about an unknown logging level and uses info' do
    warnings = load_content('config.yaml', 'log_level: loud')
    assert_equal ['[SolarWindsAPM::Config/set_log_level] Log level must be fatal/error/warn/info/debug. Using info.'], warnings
    assert_equal Logger::INFO, SolarWindsAPM.logger.level
    assert_equal Logger::INFO, OpenTelemetry.logger.level
  end

  it 'maps sql_tag and log_traceId' do
    assert_empty load_content('config.yaml', <<~YAML)
      instrumentation/development:
        ruby:
          swo_db:
            sql_tag: true
          swo_logger:
            log_traceId: true
    YAML

    assert_equal true, SolarWindsAPM::Config[:tag_sql]
    assert_equal :traced, SolarWindsAPM::Config[:log_traceId]
  end

  it 'ignores the settings that apm-ruby does not use' do
    ENV['SW_APM_SERVICE_KEY'] = 'token:from-env'

    assert_empty load_content('config.yaml', <<~YAML)
      file_format: "1.0-rc.2"
      disabled: ${OTEL_SDK_DISABLED:-true}
      resource:
        attributes_list: ${OTEL_RESOURCE_ATTRIBUTES}
      tracer_provider:
        sampler:
          swo_http:
            service_key: ${SW_APM_SERVICE_KEY}
            proxy:
              - host: <host>
      distribution:
        solarwinds:
          logging:
            level: warn
            stdout: true
      instrumentation/development:
        ruby:
          swo_db:
            sql_tag: true
            sql_tag_prepared: true
    YAML

    assert_equal 'token:from-env', SolarWindsAPM::Config[:service_key]
    assert_equal Logger::INFO, SolarWindsAPM.logger.level
    assert_equal true, SolarWindsAPM::Config[:tag_sql]
    assert_nil SolarWindsAPM::Config[:disabled]
    assert_nil SolarWindsAPM::Config[:resource]
    assert_nil SolarWindsAPM::Config[:proxy]
  end

  it 'maps the log_traceId values' do
    { 'false' => :never, 'never' => :never, 'sampled' => :sampled, 'traced' => :traced, 'always' => :always }.each do |value, expected|
      assert_empty load_content('config.yaml', "instrumentation/development: { ruby: { swo_logger: { log_traceId: #{value} } } }")
      assert_equal expected, SolarWindsAPM::Config[:log_traceId]
    end
  end

  it 'applies the other settings when log_traceId has an invalid type' do
    [123, 1.5, [1], { 'a' => 1 }].each do |value|
      SolarWindsAPM::Config[:service_key] = nil
      config = YAML.safe_load(sampler_yaml).merge('instrumentation/development' => { 'ruby' => { 'swo_logger' => { 'log_traceId' => value } } })

      assert_empty load_content('config.yaml', config.to_yaml)

      assert_equal 'token:my-service', SolarWindsAPM::Config[:service_key]
      refute_includes %i[sampled traced always], SolarWindsAPM::Config[:log_traceId]
    end
  end

  it 'keeps the precedence of environment variables for the logging level and sql_tag' do
    ENV['OTEL_LOG_LEVEL'] = 'error'
    ENV['SW_APM_TAG_SQL'] = 'false'

    load_content('config.yaml', <<~YAML)
      log_level: debug
      instrumentation/development: { ruby: { swo_db: { sql_tag: true } } }
    YAML

    assert_equal Logger::ERROR, SolarWindsAPM.logger.level
    assert_equal Logger::ERROR, OpenTelemetry.logger.level
    assert_equal false, SolarWindsAPM::Config[:tag_sql]
  end

  it 'uses the YAML level when the environment level is empty' do
    ENV['OTEL_LOG_LEVEL'] = ''

    assert_empty load_content('config.yaml', 'log_level: debug')
    assert_equal Logger::DEBUG, SolarWindsAPM.logger.level
    assert_equal Logger::DEBUG, OpenTelemetry.logger.level
    assert_equal '', ENV.fetch('OTEL_LOG_LEVEL', nil)
  end

  it 'uses info instead of YAML when the environment level is invalid' do
    ENV['OTEL_LOG_LEVEL'] = 'invalid'

    warnings = load_content('config.yaml', 'log_level: debug')
    assert_equal ['[SolarWindsAPM::Config/set_log_level] Log level must be fatal/error/warn/info/debug. Using info.'], warnings
    assert_equal Logger::INFO, SolarWindsAPM.logger.level
    assert_equal Logger::INFO, OpenTelemetry.logger.level
  end

  it 'expands a log level from an environment variable' do
    ENV['TEST_TRACING_ENABLED'] = 'warn'

    assert_empty load_content('config.yaml', 'log_level: ${TEST_TRACING_ENABLED:-info}')
    assert_equal Logger::WARN, SolarWindsAPM.logger.level
    assert_equal Logger::WARN, OpenTelemetry.logger.level
  end

  it 'expands environment variable references' do
    ENV['SW_APM_SERVICE_KEY'] = 'token:from-env'
    ENV['TEST_TRACING_ENABLED'] = 'false'

    assert_empty load_content('config.yml', <<~YAML)
      tracer_provider:
        sampler:
          swo_http:
            service_key: ${SW_APM_SERVICE_KEY}
            collector: ${UNDEFINED_COLLECTOR:-apm.collector.na-01.cloud.solarwinds.com}
            tracing_enabled: ${env:TEST_TRACING_ENABLED}
            trigger_tracing_enabled: ${UNDEFINED_TRIGGER_TRACING:-false}
    YAML

    assert_equal 'token:from-env', SolarWindsAPM::Config[:service_key]
    assert_equal :disabled, SolarWindsAPM::Config[:tracing_mode]
    assert_equal :disabled, SolarWindsAPM::Config[:trigger_tracing_mode]
    assert_equal 'apm.collector.na-01.cloud.solarwinds.com', ENV.fetch('SW_APM_COLLECTOR', nil)
  end

  it 'applies no setting when an environment variable reference is invalid' do
    SolarWindsAPM::Config[:service_key] = nil

    warnings = load_content('config.yaml', "#{sampler_yaml}distribution:\n  solarwinds:\n    logging:\n      level: ${LEVEL:?error}\n")

    assert_nil SolarWindsAPM::Config[:service_key]
    assert_equal 1, warnings.size
    assert_equal "[SolarWindsAPM::Config/load_yaml_config] Failed to load #{File.join(@tmpdir, 'config.yaml')} as YAML: " \
                 'SolarWindsAPM::YamlEnvSubstitution::InvalidReferenceError. No configuration is applied.', warnings.first
  end

  it 'accepts the YAML file extensions case-insensitively' do
    assert_empty load_content('config.YAML', sampler_yaml)
    assert_equal 'token:my-service', SolarWindsAPM::Config[:service_key]
  end

  %w[config.rb config.json config].each do |filename|
    it "warns and does not load #{filename}" do
      SolarWindsAPM::Config[:service_key] = nil

      warnings = load_content(filename, "SolarWindsAPM::Config[:config_file_marker] = 'ruby'\n#{sampler_yaml}")

      assert_nil SolarWindsAPM::Config[:config_file_marker]
      assert_nil SolarWindsAPM::Config[:service_key]
      assert_equal 1, warnings.size
      assert_includes warnings.first, 'must be a YAML file with the .yaml or .yml extension'
    end
  end

  it 'warns when no supported settings are found' do
    SolarWindsAPM::Config[:service_key] = nil

    warnings = load_content('config.yaml', "tracer_provider: {}\n")

    assert_nil SolarWindsAPM::Config[:service_key]
    assert_equal 1, warnings.size
    assert_includes warnings.first, 'No supported settings found'
  end

  it 'warns about invalid YAML' do
    warnings = load_content('config.yaml', "tracer_provider: [\n")

    assert_equal 1, warnings.size
    assert_includes warnings.first, 'Failed to load'
  end
end
