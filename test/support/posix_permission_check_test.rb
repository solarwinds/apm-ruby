# frozen_string_literal: true

# Copyright (c) 2026 SolarWinds, LLC.
# All rights reserved.

require 'minitest_helper'
require 'tmpdir'
require 'fileutils'
require 'delegate'
require './lib/solarwinds_apm/support/posix_permission_check'

describe 'SolarWindsAPM::PosixPermissionCheck' do
  def capture_warnings(&test_block)
    warnings = []
    SolarWindsAPM.logger.stub(:warn, ->(message = nil, &block) { warnings << (block ? block.call : message) }, &test_block)
    warnings
  end

  # Fake the owner of the given paths, since tests can't chown files to other users without root.
  def with_owners(uids_by_path, &test_block)
    original_lstat = File.method(:lstat)
    lstat_stub = lambda do |file|
      stat = original_lstat.call(file)
      return stat unless uids_by_path.key?(file)

      SimpleDelegator.new(stat).tap { |owned_stat| owned_stat.define_singleton_method(:uid) { uids_by_path[file] } }
    end
    File.stub(:lstat, lstat_stub, &test_block)
  end

  def failed_check_warning(path, reason)
    "[SolarWindsAPM::PosixPermissionCheck/checked_realpath] The file #{path} failed the permission check because #{reason}. " \
      'The file must not be world-writable (e.g. file permission 644), and the directories in its path must not be world-writable unless they have the sticky bit. ' \
      'Please change the permissions to fix it.'
  end

  before do
    @tmpdir = File.realpath(Dir.mktmpdir('sw_apm_posix_permission_check'))
    @dir    = File.join(@tmpdir, 'secure').tap { |d| FileUtils.mkdir_p(d) }
    @file   = File.join(@dir, 'config.rb')
    File.write(@file, "# config\n")
    File.chmod(0o644, @file)
  end

  after do
    FileUtils.rm_rf(@tmpdir)
  end

  it 'returns the real path of a file that is not world-writable' do
    assert_equal @file, SolarWindsAPM::PosixPermissionCheck.checked_realpath(@file)
  end

  it 'returns the resolved target of a symlink so that the link cannot be retargeted before loading' do
    shared_dir = File.join(@tmpdir, 'shared').tap { |d| FileUtils.mkdir_p(d) }
    File.chmod(0o1777, shared_dir)
    link = File.join(shared_dir, 'link.rb')
    File.symlink(@file, link)

    assert_equal @file, SolarWindsAPM::PosixPermissionCheck.checked_realpath(link)
  end

  it 'rejects a world-writable file' do
    File.chmod(0o666, @file)

    warnings = capture_warnings { assert_nil SolarWindsAPM::PosixPermissionCheck.checked_realpath(@file) }

    assert_equal [failed_check_warning(@file, 'the file is world-writable')], warnings
  end

  it 'rejects a file in a world-writable non-sticky directory' do
    File.chmod(0o777, @dir)

    warnings = capture_warnings { assert_nil SolarWindsAPM::PosixPermissionCheck.checked_realpath(@file) }

    assert_equal [failed_check_warning(@file, "directory #{@dir} is world-writable")], warnings
  end

  it 'rejects a file below a world-writable non-sticky ancestor directory' do
    File.chmod(0o777, @tmpdir)

    warnings = capture_warnings { assert_nil SolarWindsAPM::PosixPermissionCheck.checked_realpath(@file) }

    assert_equal [failed_check_warning(@file, "directory #{@tmpdir} is world-writable")], warnings
  end

  it 'rejects a symlink whose target is in a world-writable non-sticky directory' do
    unsafe_dir = File.join(@tmpdir, 'unsafe').tap { |d| FileUtils.mkdir_p(d) }
    target = File.join(unsafe_dir, 'config.rb')
    File.write(target, "# config\n")
    File.chmod(0o644, target)
    File.chmod(0o777, unsafe_dir)
    link = File.join(@dir, 'link.rb')
    File.symlink(target, link)

    warnings = capture_warnings { assert_nil SolarWindsAPM::PosixPermissionCheck.checked_realpath(link) }

    assert_equal [failed_check_warning(link, "directory #{unsafe_dir} is world-writable")], warnings
  end

  it 'accepts a file in a world-writable sticky directory' do
    File.chmod(0o1777, @dir)

    assert_equal @file, SolarWindsAPM::PosixPermissionCheck.checked_realpath(@file)
  end

  it 'accepts a file and directories owned by users other than root or the effective user' do
    warnings = capture_warnings do
      with_owners(@file => 4242, @dir => 4242, @tmpdir => 4242) do
        assert_equal @file, SolarWindsAPM::PosixPermissionCheck.checked_realpath(@file)
      end
    end

    assert_empty warnings
  end

  it 'rejects a file that cannot be inspected' do
    missing = File.join(@dir, 'missing.rb')

    warnings = capture_warnings { assert_nil SolarWindsAPM::PosixPermissionCheck.checked_realpath(missing) }

    assert_equal 1, warnings.size
    assert_match(%r{\A\[SolarWindsAPM::PosixPermissionCheck/checked_realpath\] Unable to inspect file #{Regexp.escape(missing)}: No such file or directory}, warnings.first)
  end

  it 'skips permission checks on Windows' do
    File.chmod(0o666, @file)

    warnings = capture_warnings do
      Gem.stub(:win_platform?, true) { assert_equal @file, SolarWindsAPM::PosixPermissionCheck.checked_realpath(@file) }
    end

    assert_empty warnings
  end
end
