# frozen_string_literal: true

# Copyright (c) 2026 SolarWinds, LLC.
# All rights reserved.

require 'stringio'
require 'simplecov'
require 'simplecov-cobertura'

# Silences the "Coverage report generated for ..." messages
module QuietFormatter
  def format(result)
    stdout = $stdout
    stderr = $stderr
    $stdout = $stderr = StringIO.new
    super
  ensure
    $stdout = stdout
    $stderr = stderr
  end
end
SimpleCov::Formatter::HTMLFormatter.prepend(QuietFormatter)
SimpleCov::Formatter::CoberturaFormatter.prepend(QuietFormatter)

SimpleCov.start do
  formatter SimpleCov::Formatter::MultiFormatter.new([
                                                       SimpleCov::Formatter::HTMLFormatter,
                                                       SimpleCov::Formatter::CoberturaFormatter
                                                     ])
end
SimpleCov.command_name ENV.fetch('SIMPLECOV_COMMAND_NAME', 'minitest')
