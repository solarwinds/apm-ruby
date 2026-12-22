# frozen_string_literal: true

# Copyright (c) 2023 SolarWinds, LLC.
# All rights reserved.

require 'minitest_helper'
require './lib/solarwinds_apm/config'

describe 'Config Enable Disable Test' do
  describe '#enable_disable_config' do
    before do
      SolarWindsAPM::Config.initialize
    end

    after do
      ENV.delete('DUMMY_KEY')
    end

    it 'with env override every config file configuration (enabled)' do
      ENV['DUMMY_KEY'] = 'enabled'
      SolarWindsAPM::Config.send(:enable_disable_config, 'DUMMY_KEY', :dummy_key, :disabled, :enabled)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal :enabled
    end

    it 'with env override every config file configuration (enabled) with default enabled' do
      ENV['DUMMY_KEY'] = 'disabled'
      SolarWindsAPM::Config.send(:enable_disable_config, 'DUMMY_KEY', :dummy_key, :enabled, :enabled)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal :disabled
    end

    it 'with env override every config file configuration (enabled) with default disabled' do
      ENV['DUMMY_KEY'] = 'disabled'
      SolarWindsAPM::Config.send(:enable_disable_config, 'DUMMY_KEY', :dummy_key, :enabled, :disabled)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal :disabled
    end

    it 'without env, obey config file configuration' do
      SolarWindsAPM::Config.send(:enable_disable_config, 'DUMMY_KEY', :dummy_key, :disabled, :enabled)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal :disabled
    end

    it 'with wrong value, use default :enabled' do
      SolarWindsAPM::Config.send(:enable_disable_config, 'DUMMY_KEY', :dummy_key, :foo, :enabled)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal :enabled
    end

    it 'with string enabled value, use default :enabled' do
      SolarWindsAPM::Config.send(:enable_disable_config, 'DUMMY_KEY', :dummy_key, 'enabled', :enabled)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal :enabled
    end

    it 'with string disabled value, use default :enabled' do
      SolarWindsAPM::Config.send(:enable_disable_config, 'DUMMY_KEY', :dummy_key, 'disabled', :enabled)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal :enabled
    end

    it 'with empty env key, use config file configuration (disabled)' do
      SolarWindsAPM::Config.send(:enable_disable_config, '', :dummy_key, :disabled, :enabled)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal :disabled
    end

    it 'with empty env key, use config file configuration (enabled)' do
      SolarWindsAPM::Config.send(:enable_disable_config, '', :dummy_key, :enabled, :enabled)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal :enabled
    end

    it 'with wrong env value and config value, use default :enabled' do
      ENV['DUMMY_KEY'] = 'foo'
      SolarWindsAPM::Config.send(:enable_disable_config, 'DUMMY_KEY', :dummy_key, :disabled, :enabled)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal :enabled
    end

    it 'with wrong env value and config value, use default :disabled' do
      ENV['DUMMY_KEY'] = 'foo'
      SolarWindsAPM::Config.send(:enable_disable_config, 'DUMMY_KEY', :dummy_key, :disabled, :disabled)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal :disabled
    end

    it 'with wrong env value and wrong config value, use default :enabled' do
      ENV['DUMMY_KEY'] = 'foo'
      SolarWindsAPM::Config.send(:enable_disable_config, 'DUMMY_KEY', :dummy_key, 'foo', :enabled)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal :enabled
    end
  end

  describe '#enable_disable_config for boolean value' do
    before do
      SolarWindsAPM::Config.initialize
    end

    after do
      ENV.delete('DUMMY_KEY')
    end

    # enable_disable_config(env_var, key, value, default, bool=false)
    it 'with correct env true override config false ' do
      ENV['DUMMY_KEY'] = 'true'
      SolarWindsAPM::Config.send(:enable_disable_config, 'DUMMY_KEY', :dummy_key, true, false, bool: true)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal true
    end

    it 'with correct env false override config false ' do
      ENV['DUMMY_KEY'] = 'false'
      SolarWindsAPM::Config.send(:enable_disable_config, 'DUMMY_KEY', :dummy_key, true, false, bool: true)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal false
    end

    it 'with wrong env, use default true' do
      ENV['DUMMY_KEY'] = 'foo'
      SolarWindsAPM::Config.send(:enable_disable_config, 'DUMMY_KEY', :dummy_key, true, true, bool: true)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal true
    end

    it 'with wrong env, use default false' do
      ENV['DUMMY_KEY'] = 'foo'
      SolarWindsAPM::Config.send(:enable_disable_config, 'DUMMY_KEY', :dummy_key, true, false, bool: true)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal false
    end

    it 'with config env true' do
      SolarWindsAPM::Config.send(:enable_disable_config, 'DUMMY_KEY', :dummy_key, true, true, bool: true)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal true
    end

    it 'with config env false' do
      SolarWindsAPM::Config.send(:enable_disable_config, 'DUMMY_KEY', :dummy_key, false, true, bool: true)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal false
    end

    it 'with wrong config env, use default false' do
      SolarWindsAPM::Config.send(:enable_disable_config, 'DUMMY_KEY', :dummy_key, 'true', false, bool: true)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal false
    end

    it 'with wrong config env, use default true' do
      SolarWindsAPM::Config.send(:enable_disable_config, 'DUMMY_KEY', :dummy_key, 'true', true, bool: true)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal true
    end

    it 'with empty env, config env true, use default false, should be true' do
      ENV['DUMMY_KEY'] = 'true'
      SolarWindsAPM::Config.send(:enable_disable_config, '', :dummy_key, true, false, bool: true)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal true
    end

    it 'with empty env, empty config env, use default false, should be false' do
      ENV['DUMMY_KEY'] = ''
      SolarWindsAPM::Config.send(:enable_disable_config, '', :dummy_key, '', false, bool: true)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal false
    end

    it 'with empty env, empty config env, use default true, should be true' do
      SolarWindsAPM::Config.send(:enable_disable_config, '', :dummy_key, '', true, bool: true)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal true
    end
  end

  describe 'enable_disable_config tested via store_config' do
    it 'uses env var when valid enabled/disabled value' do
      original = ENV.fetch('SW_APM_TRIGGER_TRACING_MODE', nil)
      ENV['SW_APM_TRIGGER_TRACING_MODE'] = 'disabled'

      set_sw_config(:trigger_tracing_mode, :enabled)
      assert_equal :disabled, SolarWindsAPM::Config[:trigger_tracing_mode]
    ensure
      if original
        ENV['SW_APM_TRIGGER_TRACING_MODE'] = original
      else
        ENV.delete('SW_APM_TRIGGER_TRACING_MODE')
      end
    end

    it 'uses default for invalid env var' do
      original = ENV.fetch('SW_APM_TRIGGER_TRACING_MODE', nil)
      ENV['SW_APM_TRIGGER_TRACING_MODE'] = 'invalid_value'

      set_sw_config(:trigger_tracing_mode, :enabled)
      assert_equal :enabled, SolarWindsAPM::Config[:trigger_tracing_mode]
    ensure
      if original
        ENV['SW_APM_TRIGGER_TRACING_MODE'] = original
      else
        ENV.delete('SW_APM_TRIGGER_TRACING_MODE')
      end
    end

    it 'accepts boolean config with true/false env var' do
      original = ENV.fetch('SW_APM_TAG_SQL', nil)
      ENV['SW_APM_TAG_SQL'] = 'true'

      set_sw_config(:tag_sql, false)
      assert_equal true, SolarWindsAPM::Config[:tag_sql]
    ensure
      if original
        ENV['SW_APM_TAG_SQL'] = original
      else
        ENV.delete('SW_APM_TAG_SQL')
      end
    end

    it 'uses default for invalid boolean env var' do
      original = ENV.fetch('SW_APM_TAG_SQL', nil)
      ENV['SW_APM_TAG_SQL'] = 'invalid_bool'

      set_sw_config(:tag_sql, true)
      assert_equal false, SolarWindsAPM::Config[:tag_sql]
    ensure
      if original
        ENV['SW_APM_TAG_SQL'] = original
      else
        ENV.delete('SW_APM_TAG_SQL')
      end
    end

    it 'accepts value from code when env var not set' do
      original = ENV.fetch('SW_APM_TRIGGER_TRACING_MODE', nil)
      ENV.delete('SW_APM_TRIGGER_TRACING_MODE')

      set_sw_config(:trigger_tracing_mode, :disabled)
      assert_equal :disabled, SolarWindsAPM::Config[:trigger_tracing_mode]
    ensure
      if original
        ENV['SW_APM_TRIGGER_TRACING_MODE'] = original
      else
        ENV.delete('SW_APM_TRIGGER_TRACING_MODE')
      end
    end

    it 'uses default for invalid code value' do
      original = ENV.fetch('SW_APM_TRIGGER_TRACING_MODE', nil)
      ENV.delete('SW_APM_TRIGGER_TRACING_MODE')

      set_sw_config(:trigger_tracing_mode, 'invalid_string')
      assert_equal :enabled, SolarWindsAPM::Config[:trigger_tracing_mode]
    ensure
      if original
        ENV['SW_APM_TRIGGER_TRACING_MODE'] = original
      else
        ENV.delete('SW_APM_TRIGGER_TRACING_MODE')
      end
    end
  end

  describe 'true?' do
    it 'returns true for string true' do
      assert SolarWindsAPM::Config.true?('true')
    end

    it 'returns true for string TRUE' do
      assert SolarWindsAPM::Config.true?('TRUE')
    end

    it 'returns false for string false' do
      refute SolarWindsAPM::Config.true?('false')
    end
  end

  describe 'boolean?' do
    it 'returns true for true' do
      assert SolarWindsAPM::Config.boolean?(true)
    end

    it 'returns true for false' do
      assert SolarWindsAPM::Config.boolean?(false)
    end

    it 'returns false for string' do
      refute SolarWindsAPM::Config.boolean?('true')
    end
  end

  describe 'symbol?' do
    it 'returns true for :enabled' do
      assert SolarWindsAPM::Config.symbol?(:enabled)
    end

    it 'returns true for :disabled' do
      assert SolarWindsAPM::Config.symbol?(:disabled)
    end

    it 'returns false for string' do
      refute SolarWindsAPM::Config.symbol?('enabled')
    end
  end
end
