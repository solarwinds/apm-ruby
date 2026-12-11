# frozen_string_literal: true

# Copyright (c) 2023 SolarWinds, LLC.
# All rights reserved.

require 'minitest_helper'
require './lib/solarwinds_apm/config'

describe 'Config Test' do
  describe 'general checking on []=' do
    # this load the default config
    # oboe_init_options_test.rb also test if env override the config file, but not include below key
    before do
      SolarWindsAPM::Config.initialize
    end

    it 'initializes with correct default values for all configuration keys' do
      assert_nil(SolarWindsAPM::Config[:sampling_rate])
      assert_nil(SolarWindsAPM::Config[:sample_rate])
      _(SolarWindsAPM::Config[:transaction_settings].class).must_equal Array
      _(SolarWindsAPM::Config[:trigger_tracing_mode]).must_equal :enabled
      _(SolarWindsAPM::Config[:tracing_mode]).must_equal :enabled
      _(SolarWindsAPM::Config[:debug_level]).must_equal 3
      _(SolarWindsAPM::Config[:log_traceId]).must_equal :never
      _(SolarWindsAPM::Config[:tag_sql]).must_equal false
    end

    it 'check SW_APM_TRIGGER_TRACING_MODE env var overriding' do
      ENV['SW_APM_TRIGGER_TRACING_MODE'] = 'disabled'
      SolarWindsAPM::Config.initialize
      _(SolarWindsAPM::Config[:trigger_tracing_mode]).must_equal :disabled
      ENV.delete('SW_APM_TRIGGER_TRACING_MODE')
    end

    it 'check SW_APM_TAG_SQL env var overriding' do
      ENV['SW_APM_TAG_SQL'] = 'true'
      SolarWindsAPM::Config.initialize
      _(SolarWindsAPM::Config[:tag_sql]).must_equal true
      ENV.delete('SW_APM_TAG_SQL')
    end
  end

  describe '[]= key handling' do
    it 'warns on deprecated sampling_rate' do
      original = SolarWindsAPM::Config[:sampling_rate]
      warned = false
      SolarWindsAPM.logger.stub(:warn, ->(_msg = nil, &block) { warned = true if block&.call&.include?('[Deprecated] sampling_rate') }) do
        SolarWindsAPM::Config[:sampling_rate] = 100
      end
      assert warned, 'Expected a deprecation warning for sampling_rate'
    ensure
      SolarWindsAPM::Config.class_variable_get(:@@config)[:sampling_rate] = original
    end

    it 'warns on deprecated sample_rate' do
      original = SolarWindsAPM::Config[:sample_rate]
      warned = false
      SolarWindsAPM.logger.stub(:warn, ->(_msg = nil, &block) { warned = true if block&.call&.include?('[Deprecated] sample_rate') }) do
        SolarWindsAPM::Config[:sample_rate] = 100
      end
      assert warned, 'Expected a deprecation warning for sample_rate'
    ensure
      SolarWindsAPM::Config.class_variable_get(:@@config)[:sample_rate] = original
    end

    it 'warns on deprecated ec2_metadata_timeout' do
      original = SolarWindsAPM::Config[:ec2_metadata_timeout]
      warned = false
      SolarWindsAPM.logger.stub(:warn, ->(_msg = nil, &block) { warned = true if block&.call&.include?(':ec2_metadata_timeout is deprecated') }) do
        SolarWindsAPM::Config[:ec2_metadata_timeout] = 1000
      end
      assert warned, 'Expected a deprecation warning for ec2_metadata_timeout'
    ensure
      SolarWindsAPM::Config.class_variable_get(:@@config)[:ec2_metadata_timeout] = original
    end

    it 'warns on deprecated http_proxy' do
      original = SolarWindsAPM::Config[:http_proxy]
      warned = false
      SolarWindsAPM.logger.stub(:warn, ->(_msg = nil, &block) { warned = true if block&.call&.include?(':http_proxy is deprecated') }) do
        SolarWindsAPM::Config[:http_proxy] = 'http://proxy'
      end
      assert warned, 'Expected a deprecation warning for http_proxy'
    ensure
      SolarWindsAPM::Config.class_variable_get(:@@config)[:http_proxy] = original
    end

    it 'warns on deprecated hostname_alias' do
      original = SolarWindsAPM::Config[:hostname_alias]
      warned = false
      SolarWindsAPM.logger.stub(:warn, ->(_msg = nil, &block) { warned = true if block&.call&.include?(':hostname_alias is deprecated') }) do
        SolarWindsAPM::Config[:hostname_alias] = 'alias'
      end
      assert warned, 'Expected a deprecation warning for hostname_alias'
    ensure
      SolarWindsAPM::Config.class_variable_get(:@@config)[:hostname_alias] = original
    end

    it 'warns on deprecated log_args' do
      original = SolarWindsAPM::Config[:log_args]
      warned = false
      SolarWindsAPM.logger.stub(:warn, ->(_msg = nil, &block) { warned = true if block&.call&.include?(':log_args is deprecated') }) do
        SolarWindsAPM::Config[:log_args] = true
      end
      assert warned, 'Expected a deprecation warning for log_args'
    ensure
      SolarWindsAPM::Config.class_variable_get(:@@config)[:log_args] = original
    end

    it 'handles tracing_mode assignment' do
      original = ENV.fetch('SW_APM_TRACING_MODE', nil)
      ENV.delete('SW_APM_TRACING_MODE')
      SolarWindsAPM::Config[:tracing_mode] = :enabled
      assert_equal :enabled, SolarWindsAPM::Config[:tracing_mode]
    ensure
      if original
        ENV['SW_APM_TRACING_MODE'] = original
      else
        ENV.delete('SW_APM_TRACING_MODE')
      end
    end

    it 'handles trigger_tracing_mode assignment' do
      original = ENV.fetch('SW_APM_TRIGGER_TRACING_MODE', nil)
      ENV.delete('SW_APM_TRIGGER_TRACING_MODE')
      SolarWindsAPM::Config[:trigger_tracing_mode] = :enabled
      assert_equal :enabled, SolarWindsAPM::Config[:trigger_tracing_mode]
    ensure
      if original
        ENV['SW_APM_TRIGGER_TRACING_MODE'] = original
      else
        ENV.delete('SW_APM_TRIGGER_TRACING_MODE')
      end
    end

    it 'handles transaction_settings with disabled regexp' do
      settings = [{ regexp: '/health', tracing: :disabled }]
      SolarWindsAPM::Config[:transaction_settings] = settings
      assert_equal [Regexp.new('/health')], SolarWindsAPM::Config[:disabled_regexps]
    end

    it 'handles transaction_settings with enabled regexp' do
      settings = [{ regexp: '/api', tracing: :enabled }]
      SolarWindsAPM::Config[:transaction_settings] = settings
      assert_equal [Regexp.new('/api')], SolarWindsAPM::Config[:enabled_regexps]
    end

    it 'handles empty transaction_settings' do
      SolarWindsAPM::Config[:transaction_settings] = []
      assert_nil SolarWindsAPM::Config[:enabled_regexps]
      assert_nil SolarWindsAPM::Config[:disabled_regexps]
    end

    it 'handles non-array transaction_settings' do
      SolarWindsAPM::Config[:transaction_settings] = 'invalid'
      assert_nil SolarWindsAPM::Config[:enabled_regexps]
      assert_nil SolarWindsAPM::Config[:disabled_regexps]
    end

    it 'handles transaction_settings with Regexp object' do
      settings = [{ regexp: %r{/health}, tracing: :disabled }]
      SolarWindsAPM::Config[:transaction_settings] = settings
      assert_equal [%r{/health}], SolarWindsAPM::Config[:disabled_regexps]
    end

    it 'handles transaction_settings with invalid regexp string' do
      settings = [{ regexp: '(invalid[', tracing: :disabled }]
      SolarWindsAPM::Config[:transaction_settings] = settings
      # Invalid regexp is ignored, so disabled_regexps should be nil
      assert_nil SolarWindsAPM::Config[:disabled_regexps]
    end

    it 'handles transaction_settings with empty regexp string' do
      settings = [{ regexp: '', tracing: :disabled }]
      SolarWindsAPM::Config[:transaction_settings] = settings
      # Empty regexp string is filtered out
      assert_nil SolarWindsAPM::Config[:disabled_regexps]
    end

    it 'handles transaction_settings with empty Regexp' do
      settings = [{ regexp: Regexp.new(''), tracing: :disabled }]
      SolarWindsAPM::Config[:transaction_settings] = settings
      # Empty Regexp (inspects as //) is filtered out
      assert_nil SolarWindsAPM::Config[:disabled_regexps]
    end

    it 'handles transaction_settings without tracing key' do
      settings = [{ regexp: '/test' }]
      SolarWindsAPM::Config[:transaction_settings] = settings
      # No tracing key defaults to disabled
      assert_equal [Regexp.new('/test')], SolarWindsAPM::Config[:disabled_regexps]
    end

    it 'handles generic key assignment' do
      SolarWindsAPM::Config[:custom_key] = 'custom_value'
      assert_equal 'custom_value', SolarWindsAPM::Config[:custom_key]
    end
  end

  describe 'update! and merge!' do
    it 'updates config with hash data' do
      SolarWindsAPM::Config.update!({ test_update_key: 'test_value' })
      assert_equal 'test_value', SolarWindsAPM::Config[:test_update_key]
    end

    it 'merge! is an alias for update!' do
      SolarWindsAPM::Config[:test_merge_key] = 'test_value'
      assert_equal 'test_value', SolarWindsAPM::Config[:test_merge_key]
    end
  end

  describe 'print_config' do
    it 'prints config without error' do
      result = SolarWindsAPM::Config.print_config
      assert_nil result
    end

    it 'does not log the service key' do
      original = SolarWindsAPM::Config[:service_key]
      SolarWindsAPM::Config[:service_key] = 'secret-api-token:my-service'
      messages = []
      SolarWindsAPM.logger.stub(:debug, ->(message = nil, &block) { messages << (block ? block.call : message) }) do
        SolarWindsAPM::Config.print_config
      end

      refute(messages.any? { |m| m.include?('secret-api-token') })
      assert_includes messages, '[SolarWindsAPM::Config/print_config] Config Key/Value: service_key, [REDACTED]'
    ensure
      SolarWindsAPM::Config[:service_key] = original
    end
  end
end
