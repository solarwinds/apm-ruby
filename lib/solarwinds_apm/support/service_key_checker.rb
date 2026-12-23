# frozen_string_literal: true

# © 2023 SolarWinds Worldwide, LLC. All rights reserved.
#
# Licensed under the Apache License, Version 2.0 (the "License"); you may not use this file except in compliance with the License. You may obtain a copy of the License at:http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software distributed under the License is distributed on an "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied. See the License for the specific language governing permissions and limitations under the License.

module SolarWindsAPM
  # ServiceKeyChecker
  # It is a service that validate the service_key
  class ServiceKeyChecker
    DEFAULT_SERVICE_NAME = 'unknown_service'

    attr_reader :token, :service_name

    # configured_service_name is the service.name given with in-code RESOURCE_ATTRIBUTES, which has the highest precedence
    def initialize(reporter, is_lambda, configured_service_name: nil)
      @reporter = reporter
      @is_lambda = is_lambda
      @configured_service_name = configured_service_name.to_s
      @token = nil
      @service_name = nil
      read_and_validate_service_key
    end

    def read_and_validate_service_key
      return unless @reporter == 'ssl'
      return if @is_lambda

      service_key = fetch_service_key
      if service_key.empty?
        SolarWindsAPM.logger.error { "[#{self.class}/#{__method__}] SW_APM_SERVICE_KEY not configured." }
        return
      end

      token, _, key_service_name = parse_service_key(service_key)
      token = token.strip
      if token.empty?
        SolarWindsAPM.logger.error do
          "[#{self.class}/#{__method__}] SW_APM_SERVICE_KEY problem. API Token in wrong format. Masked token: #{token[0..3]}...#{token[-4..]}"
        end
        return
      end

      @token = token
      @service_name = resolve_service_name(key_service_name)
    end

    private

    # precedence: in-code service.name > OTEL_SERVICE_NAME > OTEL_RESOURCE_ATTRIBUTES > (deprecated) service_key > unknown_service
    # The resolved name is written back to OTEL_SERVICE_NAME, so exported spans, sampling and log correlation all use it.
    def resolve_service_name(key_service_name)
      candidates = [@configured_service_name, fetch_otel_service_name, fetch_otel_resource_service_name, key_service_name]
      service_name = first_valid_service_name(candidates)

      if service_name.nil?
        SolarWindsAPM.logger.warn do
          "[#{self.class}/#{__method__}] No service name configured. Using #{DEFAULT_SERVICE_NAME}. Set OTEL_SERVICE_NAME or service.name in OTEL_RESOURCE_ATTRIBUTES."
        end
        service_name = DEFAULT_SERVICE_NAME
      end

      ENV['OTEL_SERVICE_NAME'] = service_name
      service_name
    end

    # blank names, or names left empty by the transformation, fall through to the next source
    def first_valid_service_name(candidates)
      candidates.each do |candidate|
        next if candidate.strip.empty?

        service_name = transform_service_name(candidate)
        return service_name unless service_name.empty?
      end
      nil
    end

    # since oboe_init_options init afte config, so [:service_key] will be present at this point
    def fetch_service_key
      ENV['SW_APM_SERVICE_KEY'] || SolarWindsAPM::Config[:service_key] || ''
    end

    def parse_service_key(service_key)
      match = service_key.match(/([^:]*)(:{0,1})(.*)/)
      return ['', '', ''] if match.nil?

      [match[1], match[2], match[3]]
    end

    def fetch_otel_service_name
      ENV['OTEL_SERVICE_NAME'] || ''
    end

    def fetch_otel_resource_service_name
      ENV['OTEL_RESOURCE_ATTRIBUTES']&.split(',')&.find do |pair|
        key, value = pair.split('=')
        break value if key == 'service.name'
      end || ''
    end

    def transform_service_name(service_name)
      name_ = service_name.dup
      name_.downcase!
      name_.gsub!(/[^a-z0-9.:_-]/, '')
      name_ = name_[0..254]
      if name_ != service_name
        SolarWindsAPM.logger.warn do
          "[#{self.class}/#{__method__}] Service Name transformed from #{service_name} to #{name_}"
        end
      end

      name_
    end
  end
end
