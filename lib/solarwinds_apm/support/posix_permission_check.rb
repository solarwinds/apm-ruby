# frozen_string_literal: true

# © 2026 SolarWinds Worldwide, LLC. All rights reserved.
#
# Licensed under the Apache License, Version 2.0 (the "License"); you may not use this file except in compliance with the License. You may obtain a copy of the License at:http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software distributed under the License is distributed on an "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied. See the License for the specific language governing permissions and limitations under the License.

module SolarWindsAPM
  ##
  # PosixPermissionCheck
  #
  # Checks a file's POSIX permissions for obviously bad settings before it is loaded (e.g. as Ruby code).
  # This only reduces risk; it does not guarantee that the file is safe to execute.
  #
  # On POSIX systems, the path is resolved to its real path (no symlinks) first. The file fails the check if
  # it is world-writable, or if any directory of the real path, up to the filesystem root, is world-writable
  # without the sticky bit.
  #
  # File ownership is not checked: depending on the OS and container runtime, a mounted file may keep the
  # host's UID or be remapped to a UID that differs from the effective user of the application.
  #
  # Callers must use the returned real path rather than the original one, because a symlink in the
  # original path could be retargeted after the check.
  #
  # Permission checks are skipped on Windows, where POSIX permission bits are not meaningful.
  #
  module PosixPermissionCheck
    ##
    # checked_realpath
    #
    # === Argument:
    #
    # * +path+ - Path of the file to verify
    #
    # === Example:
    #
    #   checked_file = SolarWindsAPM::PosixPermissionCheck.checked_realpath(config_file)
    #   load(checked_file) if checked_file
    #
    # === Returns:
    # * String - the validated real path of the file (the given path on Windows)
    # * nil - if the file fails the check (a warning with the reason is logged)
    #
    def self.checked_realpath(path)
      return path if Gem.win_platform?

      real_path = File.realpath(path)
      reason = file_problem(real_path) || directory_problem(File.dirname(real_path))
      return real_path unless reason

      SolarWindsAPM.logger.warn do
        "[#{name}/#{__method__}] The file #{path} failed the permission check because #{reason}. " \
          'The file must not be world-writable (e.g. file permission 644), and the directories in its path must not be world-writable unless they have the sticky bit. ' \
          'Please change the permissions to fix it.'
      end
      nil
    rescue SystemCallError => e
      SolarWindsAPM.logger.warn { "[#{name}/#{__method__}] Unable to inspect file #{path}: #{e.message}" }
      nil
    end

    def self.file_problem(real_path)
      'the file is world-writable' if File.lstat(real_path).world_writable?
    end

    # Walks up to the filesystem root; any ancestor failing the check could rename or replace the entries below it.
    def self.directory_problem(directory)
      loop do
        dir_stat = File.lstat(directory)
        return "directory #{directory} is world-writable" if dir_stat.world_writable? && !dir_stat.sticky?

        parent = File.dirname(directory)
        return nil if parent == directory

        directory = parent
      end
    end
    private_class_method :file_problem, :directory_problem
  end
end
