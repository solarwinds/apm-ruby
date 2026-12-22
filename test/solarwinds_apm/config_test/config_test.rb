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

    it 'leaves the settings unset so the code reading them applies the defaults' do
      %i[transaction_settings trigger_tracing_mode tracing_mode debug_level log_traceId tag_sql].each do |key|
        assert_nil(SolarWindsAPM::Config[key], "#{key} should not have a stored default")
      end
    end

    it 'loads no config file when SW_APM_CONFIG_RUBY is unset' do
      original_config_ruby = ENV.delete('SW_APM_CONFIG_RUBY')
      loaded = []

      SolarWindsAPM::Config.stub(:load_yaml_config, ->(file) { loaded << file }) { SolarWindsAPM::Config.initialize }

      assert_empty loaded
      assert_nil SolarWindsAPM::Config[:tracing_mode]
    ensure
      ENV['SW_APM_CONFIG_RUBY'] = original_config_ruby if original_config_ruby
    end

    it 'resets the settings changed before initialization' do
      SolarWindsAPM::Config[:transaction_settings] = [{ regexp: '/healthcheck' }]
      SolarWindsAPM::Config.initialize

      assert_nil SolarWindsAPM::Config[:transaction_settings]
      assert_nil SolarWindsAPM::Config[:disabled_regexps]
    end
  end

  describe '[]= key handling' do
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
      settings = [{ regexp: '/health', tracing: :disabled }, { regexp: '(invalid[', tracing: :disabled }, { regexp: '(invalid[', tracing: :enabled }]
      warnings = []
      SolarWindsAPM.logger.stub(:warn, ->(message = nil, &block) { warnings << (block ? block.call : message) }) do
        SolarWindsAPM::Config[:transaction_settings] = settings
      end

      # Invalid regexps are ignored, and reported without the pattern
      assert_equal [Regexp.new('/health')], SolarWindsAPM::Config[:disabled_regexps]
      assert_nil SolarWindsAPM::Config[:enabled_regexps]
      assert_equal([3, 2].map do |position|
        "[SolarWindsAPM::Config/compile_settings_regexp] Ignoring transaction_settings rule #{position}: problem compiling its regular expression (RegexpError)."
      end, warnings)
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

    it 'defaults nil and empty transaction_settings tracing values to disabled' do
      SolarWindsAPM::Config[:transaction_settings] = [{ regexp: '/nil', tracing: nil }, { regexp: '/empty', tracing: '' }]
      assert_equal [Regexp.new('/nil'), Regexp.new('/empty')], SolarWindsAPM::Config[:disabled_regexps]
      assert_nil SolarWindsAPM::Config[:enabled_regexps]
    end

    it 'warns about and ignores transaction_settings with an unsupported tracing value' do
      values = [false, 'false', :disable, 'disabled']
      warnings = []
      SolarWindsAPM.logger.stub(:warn, ->(message = nil, &block) { warnings << (block ? block.call : message) }) do
        SolarWindsAPM::Config[:transaction_settings] = values.map { |value| { regexp: '/test', tracing: value } } + [{ regexp: '/health', tracing: :disabled }]
      end

      assert_equal((1..values.size).map do |position|
        "[SolarWindsAPM::Config/compile_settings] Ignoring transaction_settings rule #{position}: tracing must be enabled/disabled."
      end, warnings)
      assert_equal [Regexp.new('/health')], SolarWindsAPM::Config[:disabled_regexps]
      assert_nil SolarWindsAPM::Config[:enabled_regexps]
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
