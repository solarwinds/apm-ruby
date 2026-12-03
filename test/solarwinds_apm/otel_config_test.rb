# frozen_string_literal: true

# Copyright (c) 2025 SolarWinds, LLC.
# All rights reserved.

require 'minitest_helper'
require_relative '../../lib/solarwinds_apm/config'
require './lib/solarwinds_apm/otel_config'

describe 'OTelConfig response propagator resolution, initialization validation, and config accessor' do
  describe 'resolve_response_propagator' do
    it 'creates new rack setting when none exists' do
      config_map = nil
      config_map = SolarWindsAPM::OTelConfig.class_variable_get(:@@config_map)
      original = config_map['OpenTelemetry::Instrumentation::Rack']
      config_map.delete('OpenTelemetry::Instrumentation::Rack')

      SolarWindsAPM::OTelConfig.resolve_response_propagator

      rack_setting = config_map['OpenTelemetry::Instrumentation::Rack']
      refute_nil rack_setting
      assert rack_setting[:response_propagators].is_a?(Array)
      assert_equal 1, rack_setting[:response_propagators].length
    ensure
      if config_map && original
        config_map['OpenTelemetry::Instrumentation::Rack'] = original
      elsif config_map
        config_map.delete('OpenTelemetry::Instrumentation::Rack')
      end
    end

    it 'appends to existing array of response_propagators' do
      config_map = nil
      config_map = SolarWindsAPM::OTelConfig.class_variable_get(:@@config_map)
      original = config_map['OpenTelemetry::Instrumentation::Rack']

      existing_propagator = Object.new
      config_map['OpenTelemetry::Instrumentation::Rack'] = { response_propagators: [existing_propagator] }

      SolarWindsAPM::OTelConfig.resolve_response_propagator

      rack_setting = config_map['OpenTelemetry::Instrumentation::Rack']
      assert_equal 2, rack_setting[:response_propagators].length
      assert_equal existing_propagator, rack_setting[:response_propagators][0]
    ensure
      if config_map && original
        config_map['OpenTelemetry::Instrumentation::Rack'] = original
      elsif config_map
        config_map.delete('OpenTelemetry::Instrumentation::Rack')
      end
    end

    it 'sets response_propagators when nil in existing rack setting' do
      config_map = nil
      config_map = SolarWindsAPM::OTelConfig.class_variable_get(:@@config_map)
      original = config_map['OpenTelemetry::Instrumentation::Rack']

      config_map['OpenTelemetry::Instrumentation::Rack'] = { response_propagators: nil }

      SolarWindsAPM::OTelConfig.resolve_response_propagator

      rack_setting = config_map['OpenTelemetry::Instrumentation::Rack']
      assert rack_setting[:response_propagators].is_a?(Array)
      assert_equal 1, rack_setting[:response_propagators].length
    ensure
      if config_map && original
        config_map['OpenTelemetry::Instrumentation::Rack'] = original
      elsif config_map
        config_map.delete('OpenTelemetry::Instrumentation::Rack')
      end
    end

    it 'warns when response_propagators is not an Array' do
      config_map = nil
      config_map = SolarWindsAPM::OTelConfig.class_variable_get(:@@config_map)
      original = config_map['OpenTelemetry::Instrumentation::Rack']

      config_map['OpenTelemetry::Instrumentation::Rack'] = { response_propagators: 'not_an_array' }

      SolarWindsAPM::OTelConfig.resolve_response_propagator

      # Should keep original invalid type
      rack_setting = config_map['OpenTelemetry::Instrumentation::Rack']
      assert_equal 'not_an_array', rack_setting[:response_propagators]
    ensure
      if config_map && original
        config_map['OpenTelemetry::Instrumentation::Rack'] = original
      elsif config_map
        config_map.delete('OpenTelemetry::Instrumentation::Rack')
      end
    end
  end

  describe 'initialize_with_config' do
    it 'warns and returns when no block given' do
      result = SolarWindsAPM::OTelConfig.initialize_with_config
      assert_nil result
    end

    it 'warns and returns for empty config_map' do
      nil
      original_map = nil
      config_map = SolarWindsAPM::OTelConfig.class_variable_get(:@@config_map)
      original_map = config_map.dup

      config_map.clear

      result = SolarWindsAPM::OTelConfig.initialize_with_config do |_config|
        # intentionally provide nothing
      end

      assert_nil result
    ensure
      SolarWindsAPM::OTelConfig.class_variable_set(:@@config_map, original_map) if original_map
    end
  end

  describe '[] accessor' do
    it 'returns value for given key' do
      config = nil
      config = SolarWindsAPM::OTelConfig.class_variable_get(:@@config)
      config[:test_key_otel] = 'test_value'
      assert_equal 'test_value', SolarWindsAPM::OTelConfig[:test_key_otel]
    ensure
      config&.delete(:test_key_otel)
    end

    it 'returns nil for missing key' do
      assert_nil SolarWindsAPM::OTelConfig[:nonexistent_key_xyz]
    end
  end

  describe 'agent_enabled' do
    it 'returns boolean' do
      result = SolarWindsAPM::OTelConfig.agent_enabled
      assert [true, false].include?(result)
    end
  end

  describe 'default values applied where settings are read' do
    before do
      @original_env = %w[SW_APM_TAG_SQL SW_APM_TRIGGER_TRACING_MODE].to_h { |key| [key, ENV.delete(key)] }
      SolarWindsAPM::Config.initialize
    end

    after do
      @original_env.each { |key, value| value ? ENV[key] = value : ENV.delete(key) }
      SolarWindsAPM::Config.initialize
    end

    it 'defaults tag_sql to false and trigger_tracing_mode to :enabled' do
      refute SolarWindsAPM::OTelConfig.tag_sql_enabled?
      assert_equal :enabled, SolarWindsAPM::OTelConfig.trigger_tracing_mode
    end

    it 'uses the Config value when the env var is unset' do
      SolarWindsAPM::Config[:tag_sql] = true
      SolarWindsAPM::Config[:trigger_tracing_mode] = :disabled

      assert SolarWindsAPM::OTelConfig.tag_sql_enabled?
      assert_equal :disabled, SolarWindsAPM::OTelConfig.trigger_tracing_mode
    end

    it 'applies SW_APM_TAG_SQL and SW_APM_TRIGGER_TRACING_MODE even when the Config key is not set' do
      ENV['SW_APM_TAG_SQL'] = 'TRUE'
      ENV['SW_APM_TRIGGER_TRACING_MODE'] = 'Disabled'

      assert SolarWindsAPM::OTelConfig.tag_sql_enabled?
      assert_equal :disabled, SolarWindsAPM::OTelConfig.trigger_tracing_mode
    end

    it 'lets the env var win over a Config value, and the Config value win over the default' do
      SolarWindsAPM::Config[:tag_sql] = true
      SolarWindsAPM::Config[:trigger_tracing_mode] = :disabled
      assert SolarWindsAPM::OTelConfig.tag_sql_enabled?
      assert_equal :disabled, SolarWindsAPM::OTelConfig.trigger_tracing_mode

      ENV['SW_APM_TAG_SQL'] = 'false'
      ENV['SW_APM_TRIGGER_TRACING_MODE'] = 'enabled'
      refute SolarWindsAPM::OTelConfig.tag_sql_enabled?
      assert_equal :enabled, SolarWindsAPM::OTelConfig.trigger_tracing_mode
    end

    it 'ignores invalid env values' do
      ENV['SW_APM_TAG_SQL'] = 'yes'
      ENV['SW_APM_TRIGGER_TRACING_MODE'] = 'maybe'

      refute SolarWindsAPM::OTelConfig.tag_sql_enabled?
      assert_equal :enabled, SolarWindsAPM::OTelConfig.trigger_tracing_mode
    end
  end

  describe 'defer_to_rails?' do
    def with_rails(application)
      original_rails = Object.send(:remove_const, :Rails) if defined?(Rails)
      rails = Module.new
      rails.const_set(:Railtie, Class.new)
      rails.define_singleton_method(:application) { application }
      Object.const_set(:Rails, rails)
      yield
    ensure
      Object.send(:remove_const, :Rails)
      Object.const_set(:Rails, original_rails) if original_rails
    end

    it 'defers while the Rails application is not defined yet (Bundler.require in config/application.rb)' do
      with_rails(nil) { assert SolarWindsAPM::OTelConfig.defer_to_rails? }
    end

    it 'does not defer once the Rails application is defined' do
      with_rails(Object.new) { refute SolarWindsAPM::OTelConfig.defer_to_rails? }
    end

    it 'does not defer without Rails' do
      refute SolarWindsAPM::OTelConfig.defer_to_rails?
    end
  end
end
