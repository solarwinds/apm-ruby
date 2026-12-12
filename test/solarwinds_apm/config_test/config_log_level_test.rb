# frozen_string_literal: true

# Copyright (c) 2023 SolarWinds, LLC.
# All rights reserved.

require 'minitest_helper'
require 'logger'
require './lib/solarwinds_apm/config'

describe 'Config Log Level Test' do
  describe '#set_log_level' do
    before do
      SolarWindsAPM::Config.initialize
      @current_debug_level = ENV.fetch('SW_APM_DEBUG_LEVEL', nil)
      ENV.delete('SW_APM_DEBUG_LEVEL')
    end

    after do
      ENV['SW_APM_DEBUG_LEVEL'] = @current_debug_level
    end

    it 'debug_level is out of range use default INFO' do
      SolarWindsAPM::Config[:debug_level] = 7
      SolarWindsAPM::Config.set_log_level
      _(SolarWindsAPM.logger.level).must_equal Logger::INFO
    end

    it 'debug_level is in the range' do
      SolarWindsAPM::Config[:debug_level] = 1
      SolarWindsAPM::Config.set_log_level
      _(SolarWindsAPM.logger.level).must_equal Logger::ERROR
    end

    it 'debug_level is in the range with -1 as disable sw logger' do
      SolarWindsAPM::Config[:debug_level] = -1
      SolarWindsAPM::Config.set_log_level
      _(SolarWindsAPM.logger.level).must_equal Logger::FATAL
      assert_nil(SolarWindsAPM.logger.instance_variable_get(:@logdev))
    end

    it 'env var override config' do
      ENV['SW_APM_DEBUG_LEVEL'] = '3'
      SolarWindsAPM::Config[:debug_level] = 1
      SolarWindsAPM::Config.set_log_level
      _(SolarWindsAPM.logger.level).must_equal Logger::INFO
      ENV.delete('SW_APM_DEBUG_LEVEL')
    end

    it 'env var is in the range with 2' do
      SolarWindsAPM::Config[:debug_level] = 2
      SolarWindsAPM::Config.set_log_level
      _(SolarWindsAPM.logger.level).must_equal Logger::WARN
    end

    it 'env var is in the range with 3' do
      SolarWindsAPM::Config[:debug_level] = 3
      SolarWindsAPM::Config.set_log_level
      _(SolarWindsAPM.logger.level).must_equal Logger::INFO
    end

    it 'env var is in the range with 0' do
      SolarWindsAPM::Config[:debug_level] = 0
      SolarWindsAPM::Config.set_log_level
      _(SolarWindsAPM.logger.level).must_equal Logger::FATAL
    end

    it 'env var is in the range with 4' do
      SolarWindsAPM::Config[:debug_level] = 4
      SolarWindsAPM::Config.set_log_level
      _(SolarWindsAPM.logger.level).must_equal Logger::DEBUG
    end

    it 'env var override config but out of range' do
      ENV['SW_APM_DEBUG_LEVEL'] = '7'
      SolarWindsAPM::Config[:debug_level] = 1
      SolarWindsAPM::Config.set_log_level
      _(SolarWindsAPM.logger.level).must_equal Logger::INFO
      ENV.delete('SW_APM_DEBUG_LEVEL')
    end

    it 'env var override config but out of range by less than 0' do
      ENV['SW_APM_DEBUG_LEVEL'] = '-10'
      SolarWindsAPM::Config[:debug_level] = 1
      SolarWindsAPM::Config.set_log_level
      _(SolarWindsAPM.logger.level).must_equal Logger::INFO
      ENV.delete('SW_APM_DEBUG_LEVEL')
    end
  end
end
