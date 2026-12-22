# frozen_string_literal: true

# Copyright (c) 2019 SolarWinds, LLC.
# All rights reserved.

require 'minitest_helper'
require './lib/solarwinds_apm/config'
require './lib/solarwinds_apm/support/service_key_checker'
require './lib/solarwinds_apm/support/utils'

describe 'ServiceKeyCheckerTest' do
  before do
    @env = ENV.to_hash
    # lets suppress logging, because we will log a lot of errors when testing the service_key
    @log_level = SolarWindsAPM.logger.level
    SolarWindsAPM.logger.level = 6

    ENV.delete('SW_APM_SERVICE_KEY')
    ENV.delete('OTEL_SERVICE_NAME')
    ENV.delete('OTEL_RESOURCE_ATTRIBUTES')
    SolarWindsAPM::Config[:service_key]       = nil
    SolarWindsAPM::Config[:otel_service_name] = nil
  end

  after do
    @env.each { |k, v| ENV[k] = v }

    SolarWindsAPM.logger.level = @log_level
  end

  def service_key_ok?(service_key)
    !service_key.to_s.empty?
  end

  it 'accepts token-only and token:service keys and rejects keys without a token' do
    ENV['SW_APM_SERVICE_KEY'] = nil
    SolarWindsAPM::Config[:service_key] = nil

    service_key_checker = SolarWindsAPM::ServiceKeyChecker.new('ssl', false)
    _(service_key_ok?(service_key_checker.token)).must_equal false

    SolarWindsAPM::Config[:service_key] = '22222222-2222-2222-2222-222222222222:service'
    service_key_checker = SolarWindsAPM::ServiceKeyChecker.new('ssl', false)
    _(service_key_ok?(service_key_checker.token)).must_equal true

    SolarWindsAPM::Config[:service_key] = 'CWoadXY66FXNd_e5u3nabLZ1KByYZRTi1yWJg2AcD6MHo1AA42UstbipfHfx6Hnl-821ARq'
    service_key_checker = SolarWindsAPM::ServiceKeyChecker.new('ssl', false)
    _(service_key_ok?(service_key_checker.token)).must_equal true

    SolarWindsAPM::Config[:service_key] = 'CWoadXY66FXNd_e5u3nabLZ1KByYZRTi1yWJg2AcD6MHo1AA42UstbipfHfx6Hnl-821ARq:'
    service_key_checker = SolarWindsAPM::ServiceKeyChecker.new('ssl', false)
    _(service_key_ok?(service_key_checker.token)).must_equal true

    SolarWindsAPM::Config[:service_key] =
      'CWoadXY66FXNd_e5u3nabLZ1KByYZRTi1yWJg2AcD6MHo1AA42UstbipfHfx6Hnl-821ARq:service'
    service_key_checker = SolarWindsAPM::ServiceKeyChecker.new('ssl', false)
    _(service_key_ok?(service_key_checker.token)).must_equal true

    SolarWindsAPM::Config[:service_key] = nil

    ENV['SW_APM_SERVICE_KEY'] = 'blabla'
    service_key_checker = SolarWindsAPM::ServiceKeyChecker.new('ssl', false)
    _(service_key_ok?(service_key_checker.token)).must_equal true

    ENV['SW_APM_SERVICE_KEY'] = ':service'
    service_key_checker = SolarWindsAPM::ServiceKeyChecker.new('ssl', false)
    _(service_key_ok?(service_key_checker.token)).must_equal false

    ENV['SW_APM_SERVICE_KEY'] = nil
    service_key_checker = SolarWindsAPM::ServiceKeyChecker.new('ssl', false)
    _(service_key_ok?(service_key_checker.token)).must_equal false

    ENV['SW_APM_SERVICE_KEY'] = '22222222-2222-2222-2222-222222222222:service'
    service_key_checker = SolarWindsAPM::ServiceKeyChecker.new('ssl', false)
    _(service_key_ok?(service_key_checker.token)).must_equal true

    ENV['SW_APM_SERVICE_KEY'] = 'CWoadXY66FXNd_e5u3nabLZ1KByYZRTi1yWJg2AcD6MHo1AA42UstbipfHfx6Hnl-821ARq'
    service_key_checker = SolarWindsAPM::ServiceKeyChecker.new('ssl', false)
    _(service_key_ok?(service_key_checker.token)).must_equal true

    ENV['SW_APM_SERVICE_KEY'] = 'CWoadXY66FXNd_e5u3nabLZ1KByYZRTi1yWJg2AcD6MHo1AA42UstbipfHfx6Hnl-821ARq:'
    service_key_checker = SolarWindsAPM::ServiceKeyChecker.new('ssl', false)
    _(service_key_ok?(service_key_checker.token)).must_equal true

    ENV['SW_APM_SERVICE_KEY'] = 'CWoadXY66FXNd_e5u3nabLZ1KByYZRTi1yWJg2AcD6MHo1AA42UstbipfHfx6Hnl-821ARq:service'
    service_key_checker = SolarWindsAPM::ServiceKeyChecker.new('ssl', false)
    _(service_key_ok?(service_key_checker.token)).must_equal true
  end

  it 'removes invalid characters from the service name' do
    ENV['SW_APM_SERVICE_KEY'] =
      'f7B-kZXtk1sxaJGkv-wew1244444444444444444444444IptKFVPRv0o8keDro9QbKioW4:service#####.:-_0'
    service_key_checker = SolarWindsAPM::ServiceKeyChecker.new('ssl', false)

    _(service_key_ok?(service_key_checker.token)).must_equal true
    _(service_key_checker.service_name).must_equal 'service.:-_0'
  end

  it 'transforms the service name to lower case' do
    ENV['SW_APM_SERVICE_KEY'] =
      'f7B-kZXtk1sxaJGkv-wew1244444444444444444444444IptKFVPRv0o8keDro9QbKioW4:SERVICE#####.:-_0'
    service_key_checker = SolarWindsAPM::ServiceKeyChecker.new('ssl', false)

    _(service_key_ok?(service_key_checker.token)).must_equal true
    _(service_key_checker.service_name).must_equal 'service.:-_0'
  end

  it 'shortens the service name to 255 characters' do
    ENV['SW_APM_SERVICE_KEY'] =
      "f7B-kZXtk1sxaJGkv-wew1244444444444444444444444IptKFVPRv0o8keDro9QbKioW4:SERV#_#{'1234567890' * 26}"
    service_key_checker = SolarWindsAPM::ServiceKeyChecker.new('ssl', false)

    _(service_key_ok?(service_key_checker.token)).must_equal true
    _(service_key_checker.service_name).must_equal "serv_#{'1234567890' * 25}"
  end

  it 'uses OTEL_SERVICE_NAME as service name when set and non-empty' do
    ENV['OTEL_SERVICE_NAME'] = 'abcdef'
    ENV['SW_APM_SERVICE_KEY'] =
      'CWoadXY66FXNd_e5u3nabLZ1KByYZRTi1yWJg2AcD6MHo1AA42UstbipfHfx6Hnl-821ARq:my-cool-service'
    service_key_checker = SolarWindsAPM::ServiceKeyChecker.new('ssl', false)

    _(service_key_ok?(service_key_checker.token)).must_equal true
    _(service_key_checker.service_name).must_equal 'abcdef'

    ENV['OTEL_SERVICE_NAME'] = nil
    ENV['SW_APM_SERVICE_KEY'] =
      'CWoadXY66FXNd_e5u3nabLZ1KByYZRTi1yWJg2AcD6MHo1AA42UstbipfHfx6Hnl-821ARq:my-cool-service'
    service_key_checker = SolarWindsAPM::ServiceKeyChecker.new('ssl', false)

    _(service_key_ok?(service_key_checker.token)).must_equal true
    _(service_key_checker.service_name).must_equal 'my-cool-service'

    ENV['OTEL_SERVICE_NAME']  = ''
    ENV['SW_APM_SERVICE_KEY'] =
      'CWoadXY66FXNd_e5u3nabLZ1KByYZRTi1yWJg2AcD6MHo1AA42UstbipfHfx6Hnl-821ARq:my-cool-service'
    service_key_checker = SolarWindsAPM::ServiceKeyChecker.new('ssl', false)

    _(service_key_ok?(service_key_checker.token)).must_equal true
    _(service_key_checker.service_name).must_equal 'my-cool-service'
  end

  it 'sets OTEL_SERVICE_NAME from service key when OTEL_SERVICE_NAME is not set' do
    ENV['SW_APM_SERVICE_KEY'] =
      'CWoadXY66FXNd_e5u3nabLZ1KByYZRTi1yWJg2AcD6MHo1AA42UstbipfHfx6Hnl-821ARq:my-cool-service'
    ENV['OTEL_SERVICE_NAME']  = nil
    SolarWindsAPM::ServiceKeyChecker.new('ssl', false)

    _(ENV.fetch('OTEL_SERVICE_NAME', nil)).must_equal 'my-cool-service'

    ENV['OTEL_SERVICE_NAME']  = nil
    ENV['SW_APM_SERVICE_KEY'] = 'CWoadXY66FXNd_e5u3nabLZ1KByYZRTi1yWJg2AcD6MHo1AA42UstbipfHfx6Hnl-821ARq'
    SolarWindsAPM::ServiceKeyChecker.new('ssl', false)

    _(ENV.fetch('OTEL_SERVICE_NAME', nil)).must_equal 'unknown_service'

    ENV['OTEL_SERVICE_NAME']  = nil
    ENV['SW_APM_SERVICE_KEY'] = 'CWoadXY66FXNd_e5u3nabLZ1KByYZRTi1yWJg2AcD6MHo1AA42UstbipfHfx6Hnl-821ARq:'
    SolarWindsAPM::ServiceKeyChecker.new('ssl', false)

    _(ENV.fetch('OTEL_SERVICE_NAME', nil)).must_equal 'unknown_service'
  end

  it 'resolves service name with OTEL_SERVICE_NAME over OTEL_RESOURCE_ATTRIBUTES and service key' do
    ENV['SW_APM_SERVICE_KEY'] =
      'CWoadXY66FXNd_e5u3nabLZ1KByYZRTi1yWJg2AcD6MHo1AA42UstbipfHfx6Hnl-821ARq:my-cool-service'
    ENV['OTEL_SERVICE_NAME']  = nil
    ENV['OTEL_RESOURCE_ATTRIBUTES'] = 'service.name=my-chill-service'
    SolarWindsAPM::ServiceKeyChecker.new('ssl', false)

    _(ENV.fetch('OTEL_SERVICE_NAME', nil)).must_equal 'my-chill-service'

    ENV['SW_APM_SERVICE_KEY'] =
      'CWoadXY66FXNd_e5u3nabLZ1KByYZRTi1yWJg2AcD6MHo1AA42UstbipfHfx6Hnl-821ARq:my-cool-service'
    ENV['OTEL_SERVICE_NAME']  = 'my-service-name'
    ENV['OTEL_RESOURCE_ATTRIBUTES'] = 'service.name=my-chill-service'
    SolarWindsAPM::ServiceKeyChecker.new('ssl', false)

    _(ENV.fetch('OTEL_SERVICE_NAME', nil)).must_equal 'my-service-name'

    ENV['SW_APM_SERVICE_KEY'] =
      'CWoadXY66FXNd_e5u3nabLZ1KByYZRTi1yWJg2AcD6MHo1AA42UstbipfHfx6Hnl-821ARq:my-cool-service'
    ENV['OTEL_SERVICE_NAME']  = 'my-service-name'
    ENV['OTEL_RESOURCE_ATTRIBUTES'] = nil
    SolarWindsAPM::ServiceKeyChecker.new('ssl', false)

    _(ENV.fetch('OTEL_SERVICE_NAME', nil)).must_equal 'my-service-name'

    ENV['SW_APM_SERVICE_KEY'] =
      'CWoadXY66FXNd_e5u3nabLZ1KByYZRTi1yWJg2AcD6MHo1AA42UstbipfHfx6Hnl-821ARq:my-cool-service'
    ENV['OTEL_SERVICE_NAME']  = nil
    ENV['OTEL_RESOURCE_ATTRIBUTES'] = nil
    SolarWindsAPM::ServiceKeyChecker.new('ssl', false)

    _(ENV.fetch('OTEL_SERVICE_NAME', nil)).must_equal 'my-cool-service'

    ENV['SW_APM_SERVICE_KEY'] = 'CWoadXY66FXNd_e5u3nabLZ1KByYZRTi1yWJg2AcD6MHo1AA42UstbipfHfx6Hnl-821ARq:'
    ENV['OTEL_SERVICE_NAME']  = nil
    ENV['OTEL_RESOURCE_ATTRIBUTES'] = nil
    SolarWindsAPM::ServiceKeyChecker.new('ssl', false)

    _(ENV.fetch('OTEL_SERVICE_NAME', nil)).must_equal 'unknown_service'

    ENV['SW_APM_SERVICE_KEY'] = 'CWoadXY66FXNd_e5u3nabLZ1KByYZRTi1yWJg2AcD6MHo1AA42UstbipfHfx6Hnl-821ARq:'
    ENV['OTEL_SERVICE_NAME']  = 'my-cool-service'
    ENV['OTEL_RESOURCE_ATTRIBUTES'] = nil
    SolarWindsAPM::ServiceKeyChecker.new('ssl', false)

    _(ENV.fetch('OTEL_SERVICE_NAME', nil)).must_equal 'my-cool-service'

    ENV['SW_APM_SERVICE_KEY'] = 'CWoadXY66FXNd_e5u3nabLZ1KByYZRTi1yWJg2AcD6MHo1AA42UstbipfHfx6Hnl-821ARq:'
    ENV['OTEL_SERVICE_NAME']  = nil
    ENV['OTEL_RESOURCE_ATTRIBUTES'] = 'service.name=my-chill-service'
    SolarWindsAPM::ServiceKeyChecker.new('ssl', false)

    _(ENV.fetch('OTEL_SERVICE_NAME', nil)).must_equal 'my-chill-service'

    ENV['SW_APM_SERVICE_KEY'] = 'CWoadXY66FXNd_e5u3nabLZ1KByYZRTi1yWJg2AcD6MHo1AA42UstbipfHfx6Hnl-821ARq:'
    ENV['OTEL_SERVICE_NAME']  = 'my-cool-service'
    ENV['OTEL_RESOURCE_ATTRIBUTES'] = 'service.name=my-chill-service'
    SolarWindsAPM::ServiceKeyChecker.new('ssl', false)

    _(ENV.fetch('OTEL_SERVICE_NAME', nil)).must_equal 'my-cool-service'

    ENV['SW_APM_SERVICE_KEY'] = 'CWoadXY66FXNd_e5u3nabLZ1KByYZRTi1yWJg2AcD6MHo1AA42UstbipfHfx6Hnl-821ARq'
    ENV['OTEL_SERVICE_NAME']  = nil
    ENV['OTEL_RESOURCE_ATTRIBUTES'] = nil
    SolarWindsAPM::ServiceKeyChecker.new('ssl', false)

    _(ENV.fetch('OTEL_SERVICE_NAME', nil)).must_equal 'unknown_service'
  end

  it 'falls back to unknown_service for a token-only key without any other service name' do
    ENV['SW_APM_SERVICE_KEY'] = 'CWoadXY66FXNd_e5u3nabLZ1KByYZRTi1yWJg2AcD6MHo1AA42UstbipfHfx6Hnl-821ARq'
    checker = SolarWindsAPM::ServiceKeyChecker.new('ssl', false)

    _(checker.service_name).must_equal 'unknown_service'

    ENV['OTEL_SERVICE_NAME'] = 'my-service'
    checker = SolarWindsAPM::ServiceKeyChecker.new('ssl', false)

    _(checker.service_name).must_equal 'my-service'
  end

  it 'rejects whitespace-only tokens and accepts nonblank token-only keys' do
    [' ', "  \t", '   :my-service'].each do |service_key|
      ENV['SW_APM_SERVICE_KEY'] = service_key
      checker = SolarWindsAPM::ServiceKeyChecker.new('ssl', false)

      assert_nil checker.token, "expected #{service_key.inspect} to be rejected"
      assert_nil checker.service_name
    end

    ENV['SW_APM_SERVICE_KEY'] = 'CWoadXY66FXNd_e5u3nabLZ1KByYZRTi1yWJg2AcD6MHo1AA42UstbipfHfx6Hnl-821ARq'
    checker = SolarWindsAPM::ServiceKeyChecker.new('ssl', false)

    _(checker.token).must_equal 'CWoadXY66FXNd_e5u3nabLZ1KByYZRTi1yWJg2AcD6MHo1AA42UstbipfHfx6Hnl-821ARq'
  end

  it 'writes the fallback to OTEL_SERVICE_NAME when it is empty or blank' do
    ENV['SW_APM_SERVICE_KEY'] = 'CWoadXY66FXNd_e5u3nabLZ1KByYZRTi1yWJg2AcD6MHo1AA42UstbipfHfx6Hnl-821ARq'

    ['', '   '].each do |blank|
      ENV['OTEL_SERVICE_NAME'] = blank
      checker = SolarWindsAPM::ServiceKeyChecker.new('ssl', false)

      _(checker.service_name).must_equal 'unknown_service'
      _(ENV.fetch('OTEL_SERVICE_NAME', nil)).must_equal 'unknown_service'
    end

    ENV['OTEL_SERVICE_NAME'] = '   '
    ENV['OTEL_RESOURCE_ATTRIBUTES'] = 'service.name=my-chill-service'
    checker = SolarWindsAPM::ServiceKeyChecker.new('ssl', false)

    _(checker.service_name).must_equal 'my-chill-service'
  end

  it 'writes the normalized service name back to OTEL_SERVICE_NAME' do
    ENV['SW_APM_SERVICE_KEY'] = 'CWoadXY66FXNd_e5u3nabLZ1KByYZRTi1yWJg2AcD6MHo1AA42UstbipfHfx6Hnl-821ARq'
    ENV['OTEL_SERVICE_NAME']  = 'Payments'
    checker = SolarWindsAPM::ServiceKeyChecker.new('ssl', false)

    _(checker.service_name).must_equal 'payments'
    _(ENV.fetch('OTEL_SERVICE_NAME', nil)).must_equal 'payments'
  end

  it 'gives the in-code service name precedence over every environment source' do
    ENV['SW_APM_SERVICE_KEY'] = 'CWoadXY66FXNd_e5u3nabLZ1KByYZRTi1yWJg2AcD6MHo1AA42UstbipfHfx6Hnl-821ARq:key-service'
    ENV['OTEL_SERVICE_NAME']  = 'env-service'
    ENV['OTEL_RESOURCE_ATTRIBUTES'] = 'service.name=resource-service'
    checker = SolarWindsAPM::ServiceKeyChecker.new('ssl', false, configured_service_name: 'In-Code Service')

    _(checker.service_name).must_equal 'in-codeservice'
    _(ENV.fetch('OTEL_SERVICE_NAME', nil)).must_equal 'in-codeservice'

    ENV['OTEL_SERVICE_NAME'] = 'env-service'
    checker = SolarWindsAPM::ServiceKeyChecker.new('ssl', false, configured_service_name: '')

    _(checker.service_name).must_equal 'env-service'
  end

  it 'returns nil token for non-ssl reporter' do
    checker = SolarWindsAPM::ServiceKeyChecker.new('udp', false)
    assert_nil checker.token
    assert_nil checker.service_name
  end

  it 'returns nil token for lambda environment' do
    checker = SolarWindsAPM::ServiceKeyChecker.new('ssl', true)
    assert_nil checker.token
    assert_nil checker.service_name
  end
end
