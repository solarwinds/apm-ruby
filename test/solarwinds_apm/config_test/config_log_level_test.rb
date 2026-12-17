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

  it 'configures both loggers during automatic and manual initialization' do
    Dir.mktmpdir('sw_apm_log_level') do |dir|
      path = File.join(dir, 'config.yaml')
      File.write(path, "log_level: debug\n")
      File.chmod(0o644, path)
      script = <<~RUBY
        require 'opentelemetry-api'
        OpenTelemetry.logger.level = Logger::FATAL if ENV['TEST_PRELOAD_LOGGER'] == 'true'
        require 'solarwinds_apm'
        if ENV['SW_APM_AUTO_CONFIGURE'] == 'false'
          ENV['OTEL_LOG_LEVEL'] = ENV['TEST_MANUAL_LEVEL'] if ENV['TEST_MANUAL_LEVEL']
          SolarWindsAPM::OTelConfig.initialize_with_config { |config| config['RESOURCE_ATTRIBUTES'] = {} }
        end
        abort 'agent not initialized' unless SolarWindsAPM::OTelConfig.agent_enabled
        expected = Logger.const_get(ENV.fetch('TEST_EXPECTED_LEVEL'))
        abort 'wrong logger levels' unless SolarWindsAPM.logger.level == expected && OpenTelemetry.logger.level == expected
      RUBY

      scenarios = [
        ['true', nil, 'true', 'DEBUG', nil],
        ['false', nil, 'true', 'DEBUG', nil],
        ['false', nil, 'true', 'ERROR', 'error'],
        ['true', 'error', 'true', 'ERROR', nil],
        ['true', '', 'false', 'DEBUG', nil],
        ['true', 'invalid', 'false', 'INFO', nil]
      ]
      scenarios.each do |automatic, env_level, preload, expected, manual_level|
        env = { 'SW_APM_CONFIG_RUBY' => path, 'SW_APM_AUTO_CONFIGURE' => automatic, 'OTEL_LOG_LEVEL' => env_level,
                'TEST_PRELOAD_LOGGER' => preload, 'TEST_EXPECTED_LEVEL' => expected, 'TEST_MANUAL_LEVEL' => manual_level,
                'SW_APM_ENABLED' => 'true',
                'AWS_LAMBDA_FUNCTION_NAME' => 'log-level-test', 'OTEL_TRACES_EXPORTER' => 'none',
                'OTEL_METRICS_EXPORTER' => 'none', 'OTEL_LOGS_EXPORTER' => 'none' }
        _stdout, stderr, status = Open3.capture3(env, RbConfig.ruby, '-Ilib', '-e', script)
        assert status.success?, "#{[automatic, env_level, preload]}: #{stderr}"
      end
    end
  end
end
