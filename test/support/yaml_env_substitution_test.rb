# frozen_string_literal: true

# Copyright (c) 2026 SolarWinds, LLC.
# All rights reserved.

require 'minitest_helper'
require './lib/solarwinds_apm/support/yaml_env_substitution'

describe 'SolarWindsAPM::YamlEnvSubstitution' do
  env = { 'STRING_VALUE' => 'value', 'BOOL_VALUE' => 'true', 'INT_VALUE' => '1', 'FLOAT_VALUE' => '1.1',
          'HEX_VALUE' => '0xdeadbeef', 'EMPTY_VALUE' => '', 'INVALID_MAP_VALUE' => "value\nkey:value",
          'REPLACE_ME' => '${DO_NOT_REPLACE_ME}', 'DO_NOT_REPLACE_ME' => 'Never use this value',
          'VALUE_WITH_ESCAPE' => 'value$$' }

  before do
    @original_env = ENV.to_h.slice(*env.keys, 'UNDEFINED_KEY')
    ENV.update(env)
    ENV.delete('UNDEFINED_KEY')
  end

  after do
    (env.keys + ['UNDEFINED_KEY']).each { |k| ENV.delete(k) }
    ENV.update(@original_env)
  end

  def load_value(yaml_value)
    SolarWindsAPM::YamlEnvSubstitution.safe_load("key: #{yaml_value}")['key']
  end

  # Examples of https://github.com/open-telemetry/opentelemetry-specification/blob/main/specification/configuration/data-model.md#environment-variable-substitution
  {
    '${STRING_VALUE}' => 'value',
    '${BOOL_VALUE}' => true,
    '${INT_VALUE}' => 1,
    '${FLOAT_VALUE}' => 1.1,
    '${HEX_VALUE}' => 3_735_928_559,
    '"${STRING_VALUE}"' => 'value',
    '"${BOOL_VALUE}"' => 'true',
    '"${INT_VALUE}"' => '1',
    "'${FLOAT_VALUE}'" => '1.1',
    '"${HEX_VALUE}"' => '0xdeadbeef',
    '${env:STRING_VALUE}' => 'value',
    '${INVALID_MAP_VALUE}' => "value\nkey:value",
    'foo ${STRING_VALUE} ${FLOAT_VALUE}' => 'foo value 1.1',
    '${UNDEFINED_KEY}' => nil,
    '${UNDEFINED_KEY:-fallback}' => 'fallback',
    '${EMPTY_VALUE:-fallback}' => 'fallback',
    '${STRING_VALUE:-fallback}' => 'value',
    '${UNDEFINED_KEY:-false}' => false,
    '${REPLACE_ME}' => '${DO_NOT_REPLACE_ME}',
    '${UNDEFINED_KEY:-${STRING_VALUE}}' => '${STRING_VALUE}',
    '$${STRING_VALUE}' => '${STRING_VALUE}',
    '$$${STRING_VALUE}' => '$value',
    '$$$${STRING_VALUE}' => '$${STRING_VALUE}',
    '$${STRING_VALUE:-fallback}' => '${STRING_VALUE:-fallback}',
    '$${STRING_VALUE:-${STRING_VALUE}}' => '${STRING_VALUE:-value}',
    '${UNDEFINED_KEY:-$${UNDEFINED_KEY}}' => '${UNDEFINED_KEY:-${UNDEFINED_KEY}}',
    '${VALUE_WITH_ESCAPE}' => 'value$$',
    'a $$ b' => 'a $ b',
    'a $ b' => 'a $ b'
  }.each do |yaml_value, expected|
    it "resolves key: #{yaml_value} to #{expected.inspect}" do
      expected.nil? ? assert_nil(load_value(yaml_value)) : assert_equal(expected, load_value(yaml_value))
    end
  end

  it 'does not expand mapping keys' do
    assert_equal({ '${STRING_VALUE}' => 'value' }, SolarWindsAPM::YamlEnvSubstitution.safe_load('${STRING_VALUE}: value'))
  end

  it 'expands sequence items and values shared through aliases' do
    data = SolarWindsAPM::YamlEnvSubstitution.safe_load("a: &shared ${STRING_VALUE}\nb: *shared\nc:\n  - ${INT_VALUE}\n  - x")

    assert_equal({ 'a' => 'value', 'b' => 'value', 'c' => [1, 'x'] }, data)
  end

  %w[${STRING_VALUE:?error} ${1API_KEY} ${API_$KEY} ${sys:STRING_VALUE}].each do |reference|
    it "raises for the invalid reference #{reference}" do
      assert_raises(SolarWindsAPM::YamlEnvSubstitution::InvalidReferenceError) do
        SolarWindsAPM::YamlEnvSubstitution.safe_load("valid: ${STRING_VALUE}\nkey: #{reference}")
      end
    end
  end

  it 'does not load arbitrary classes' do
    assert_raises(Psych::DisallowedClass) { SolarWindsAPM::YamlEnvSubstitution.safe_load('key: !ruby/object:Object {}') }
  end

  it 'returns nil for empty content' do
    assert_nil SolarWindsAPM::YamlEnvSubstitution.safe_load('')
  end
end
