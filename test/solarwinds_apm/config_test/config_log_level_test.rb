# frozen_string_literal: true

# Copyright (c) 2023 SolarWinds, LLC.
# All rights reserved.

require 'minitest_helper'
require 'open3'
require 'rbconfig'
require 'stringio'
require 'tmpdir'
require './lib/solarwinds_apm/config'

describe 'Config Log Level Test' do
  def assert_initialization_scenario(scenario)
    Dir.mktmpdir('sw_apm_log_level') do |dir|
      path = File.join(dir, 'config.yaml')
      File.write(path, "log_level: debug\n")
      File.chmod(0o644, path)
      script = <<~RUBY
        require 'opentelemetry-api'
        OpenTelemetry.logger.level = Logger::FATAL if ENV['TEST_PRELOAD_LOGGER'] == 'true'
        require 'solarwinds_apm'
        if ENV['SW_APM_AUTO_CONFIGURE'] == 'false'
          ENV['OTEL_LOG_LEVEL'] = ENV['TEST_MANUAL_LEVEL'] if ENV.key?('TEST_MANUAL_LEVEL')
          SolarWindsAPM::OTelConfig.initialize_with_config { |config| config['RESOURCE_ATTRIBUTES'] = {} }
        end
        abort 'agent not initialized' unless SolarWindsAPM::OTelConfig.agent_enabled
        expected = Logger.const_get(ENV.fetch('TEST_EXPECTED_LEVEL'))
        abort 'wrong logger levels' unless SolarWindsAPM.logger.level == expected && OpenTelemetry.logger.level == expected
      RUBY

      env = {
        'SW_APM_CONFIG_RUBY' => path,
        'SW_APM_AUTO_CONFIGURE' => scenario.fetch(:auto_configure) ? 'true' : 'false',
        'SW_APM_ENABLED' => 'true',
        'SW_APM_DEBUG_LEVEL' => nil,
        'OTEL_LOG_LEVEL' => scenario.fetch(:env_level),
        'TEST_PRELOAD_LOGGER' => scenario.fetch(:preload_logger, true).to_s,
        'TEST_EXPECTED_LEVEL' => scenario.fetch(:expected_level),
        'TEST_MANUAL_LEVEL' => scenario[:manual_level],
        'AWS_LAMBDA_FUNCTION_NAME' => 'log-level-test',
        'OTEL_TRACES_EXPORTER' => 'none',
        'OTEL_METRICS_EXPORTER' => 'none',
        'OTEL_LOGS_EXPORTER' => 'none'
      }
      _stdout, stderr, status = Open3.capture3(env, RbConfig.ruby, '-Ilib', '-e', script)
      assert status.success?, "#{scenario.fetch(:name)}: #{stderr}"
    end
  end

  before do
    @original_env = ENV.to_h.slice('OTEL_LOG_LEVEL', 'SW_APM_DEBUG_LEVEL', 'SW_APM_CONFIG_RUBY')
    %w[OTEL_LOG_LEVEL SW_APM_DEBUG_LEVEL SW_APM_CONFIG_RUBY].each { |key| ENV.delete(key) }
    @sw_level = SolarWindsAPM.logger.level
    @otel_logger = OpenTelemetry.logger
    @otel_level = @otel_logger.level
    SolarWindsAPM::Config.initialize
  end

  after do
    %w[OTEL_LOG_LEVEL SW_APM_DEBUG_LEVEL SW_APM_CONFIG_RUBY].each { |key| ENV.delete(key) }
    ENV.update(@original_env)
    OpenTelemetry.logger = @otel_logger
    SolarWindsAPM::Config.initialize
    SolarWindsAPM.logger.level = @sw_level
    @otel_logger.level = @otel_level
  end

  it 'applies each environment log level to both existing loggers' do
    { 'debug' => Logger::DEBUG, 'info' => Logger::INFO, 'warn' => Logger::WARN,
      'error' => Logger::ERROR, 'fatal' => Logger::FATAL }.each do |name, level|
      ENV['OTEL_LOG_LEVEL'] = name
      SolarWindsAPM::Config.set_log_level

      assert_equal level, SolarWindsAPM.logger.level
      assert_equal level, OpenTelemetry.logger.level
      assert_equal name, ENV.fetch('OTEL_LOG_LEVEL', nil)
    end
  end

  it 'ignores the removed SW_APM_DEBUG_LEVEL setting' do
    ENV['SW_APM_DEBUG_LEVEL'] = '5'
    SolarWindsAPM::Config[:debug_level] = 4
    SolarWindsAPM::Config.set_log_level

    assert_equal Logger::INFO, SolarWindsAPM.logger.level
    assert_equal Logger::INFO, OpenTelemetry.logger.level
  ensure
    SolarWindsAPM::Config[:debug_level] = nil
  end

  it 'filters messages at the chosen level in both loggers' do
    original_sw_logger = SolarWindsAPM.logger
    sw_output = StringIO.new
    otel_output = StringIO.new
    SolarWindsAPM.logger = Logger.new(sw_output)
    OpenTelemetry.logger = Logger.new(otel_output)
    [SolarWindsAPM.logger, OpenTelemetry.logger].each { |logger| logger.formatter = ->(_severity, _time, _progname, message) { "#{message}\n" } }
    ENV['OTEL_LOG_LEVEL'] = 'warn'

    SolarWindsAPM::Config.set_log_level
    [SolarWindsAPM.logger, OpenTelemetry.logger].each do |logger|
      logger.info('hidden')
      logger.warn('visible')
    end

    assert_equal "visible\n", sw_output.string
    assert_equal "visible\n", otel_output.string
  ensure
    SolarWindsAPM.logger = original_sw_logger
  end

  it 'warns and uses info for an invalid environment value' do
    ENV['OTEL_LOG_LEVEL'] = 'invalid'
    warnings = []
    SolarWindsAPM.logger.stub(:warn, ->(_message = nil, &block) { warnings << block.call }) do
      SolarWindsAPM::Config.set_log_level
    end

    assert_equal ['[SolarWindsAPM::Config/set_log_level] Log level must be fatal/error/warn/info/debug. Using info.'], warnings
    assert_equal Logger::INFO, SolarWindsAPM.logger.level
    assert_equal Logger::INFO, OpenTelemetry.logger.level
    assert_equal 'invalid', ENV.fetch('OTEL_LOG_LEVEL', nil)
  end

  it 'warns when a custom OpenTelemetry logger cannot set its level' do
    OpenTelemetry.logger = Object.new
    warnings = []
    SolarWindsAPM.logger.stub(:warn, ->(_message = nil, &block) { warnings << block.call }) do
      SolarWindsAPM::Config.set_log_level
    end

    assert_equal ['[SolarWindsAPM::Config/apply_otel_log_level] OpenTelemetry logger does not support setting its log level.'], warnings
  end

  it 'uses OTEL_LOG_LEVEL over YAML during automatic and manual initialization' do
    [
      {
        name: 'env level overrides YAML (automatic)',
        auto_configure: true,
        env_level: 'error',
        expected_level: 'ERROR'
      },
      {
        name: 'env level overrides YAML (manual)',
        auto_configure: false,
        env_level: nil,
        manual_level: 'error',
        expected_level: 'ERROR'
      }
    ].each { |scenario| assert_initialization_scenario(scenario) }
  end

  it 'uses the YAML level when OTEL_LOG_LEVEL is unset' do
    assert_initialization_scenario(
      name: 'YAML level is used when env var is absent (automatic)',
      auto_configure: true,
      env_level: nil,
      expected_level: 'DEBUG'
    )
  end

  it 'falls back to YAML for an empty OTEL_LOG_LEVEL' do
    assert_initialization_scenario(
      name: 'empty env var falls back to YAML',
      auto_configure: true,
      env_level: '',
      preload_logger: false,
      expected_level: 'DEBUG'
    )
  end

  it 'falls back to info for an invalid OTEL_LOG_LEVEL' do
    assert_initialization_scenario(
      name: 'invalid env value falls back to info',
      auto_configure: true,
      env_level: 'invalid',
      preload_logger: false,
      expected_level: 'INFO'
    )
  end
end
