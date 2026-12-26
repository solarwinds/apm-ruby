# frozen_string_literal: true

# Copyright (c) 2024 SolarWinds, LLC.
# All rights reserved.

require 'initest_helper'

describe 'solarwinds_apm_init_3' do
  it 'activates SolarWinds APIs after manual OpenTelemetry initialization' do
    log_output = StringIO.new
    SolarWindsAPM.logger = Logger.new(log_output)

    ENV['SW_APM_AUTO_CONFIGURE'] = 'false'
    ENV['AWS_LAMBDA_FUNCTION_NAME'] = 'manual-init-test'
    ENV['OTEL_TRACES_EXPORTER'] = 'none'
    ENV['OTEL_METRICS_EXPORTER'] = 'none'
    ENV['OTEL_LOGS_EXPORTER'] = 'none'

    require './lib/solarwinds_apm'
    assert_includes log_output.string, 'SW_APM_AUTO_CONFIGURE set to false.'

    SolarWindsAPM::OTelConfig.initialize_with_config { |config| assert_empty config }
    refute SolarWindsAPM::OTelConfig.agent_enabled
    assert_equal SolarWindsAPM::API::CurrentTraceInfo, SolarWindsAPM::API.method(:current_trace_info).owner
    refute SolarWindsAPM::API.solarwinds_ready?(0)

    before_init_span = nil
    SolarWindsAPM::API.in_span('before-manual-init') { |span| before_init_span = span }
    refute before_init_span.context.valid?

    SolarWindsAPM::Config.send(:store_config, :log_traceId, :always)
    SolarWindsAPM::OTelConfig.initialize_with_config do |config|
      config['RESOURCE_ATTRIBUTES'] = { 'manual.init' => 'enabled' }
    end

    assert SolarWindsAPM::OTelConfig.agent_enabled
    assert_equal SolarWindsAPM::API::CurrentTraceInfo, SolarWindsAPM::API.method(:current_trace_info).owner
    refute SolarWindsAPM::API.solarwinds_ready?(0)
    OpenTelemetry.tracer_provider.sampler = OpenTelemetry::SDK::Trace::Samplers::ALWAYS_ON
    refute SolarWindsAPM::API.solarwinds_ready?(0)

    transaction_name_result = nil
    trace_info = nil
    expected_log = nil
    SolarWindsAPM::API.in_span('after-manual-init') do |span|
      assert span.context.valid?
      transaction_name_result = SolarWindsAPM::API.set_transaction_name('manual-init-transaction')
      transaction_id = "#{span.context.hex_trace_id}-#{span.context.hex_span_id}"
      assert_equal 'manual-init-transaction', SolarWindsAPM::OTelConfig[:metrics_processor].txn_manager.get(transaction_id)
      trace_info = SolarWindsAPM::API.current_trace_info
      expected_log = "trace_id=#{span.context.hex_trace_id} span_id=#{span.context.hex_span_id} " \
                     "trace_flags=01 resource.service.name=#{ENV.fetch('OTEL_SERVICE_NAME', nil)}"
    end

    assert transaction_name_result
    assert_instance_of SolarWindsAPM::API::CurrentTraceInfo::TraceInfo, trace_info
    assert_match(/\A[0-9a-f]{32}\z/, trace_info.trace_id)
    assert_match(/\A[0-9a-f]{16}\z/, trace_info.span_id)
    assert_equal expected_log, trace_info.for_log
  end
end
