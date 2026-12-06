# Copyright (C) 2012-2026  Sutou Kouhei <kou@clear-code.com>
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with this program.  If not, see <http://www.gnu.org/licenses/>.

require "grntest/executors/base-executor"

module Grntest
  module Executors
    class StandardIOExecutor < BaseExecutor
      def initialize(input, output, context)
        super(context)
        @input = input
        @output = output
      end

      def send_command(command)
        command_line = command.original_source
        if !command.key?(:output_type) and @output_type
          command_line = command_line.sub(/$/, " --output_type #{@output_type}")
        end
        @benchmark_result.measure do
          begin
            debug_input(command_line)
            @input.print(command_line)
            @input.print("\n")
            @input.flush
          rescue SystemCallError
            raise GroongaExited.new("groonga exited: " +
                                    "failed to send <#{command.name}>: " +
                                    $!.message)
          end
          read_output(command)
        end
      end

      def ensure_groonga_ready
        begin
          @input.print("status\n")
          @input.flush
        rescue SystemCallError
          raise Error.new("groonga exited before it got ready: " +
                          "failed to send <status>: #{$!.message}")
        end
        timeout = @context.timeout
        timeout = nil if timeout.zero?
        unless IO.select([@output], [], [], timeout)
          raise Error.new("groonga didn't respond to status " +
                          "in #{timeout}s")
        end
        @raw_status_response = @output.gets
        if @raw_status_response.nil?
          raise Error.new("groonga exited before it got ready")
        end
      rescue Error
        log_error(extract_important_messages(read_all_log))
        raise
      end

      def create_sub_executor(context)
        self.class.new(@input, @output, context)
      end

      private
      def read_output(command)
        options = {}
        if may_slow_command?(command)
          options[:first_timeout] = @long_read_timeout
        end
        if may_stream_output_command?(command)
          options[:stream_output] = true
        end
        read_all_readable_content(@output, options)
      end

      MAY_SLOW_COMMANDS = [
        "column_create",
        "delete",
        "load",
        "logical_table_remove",
        "plugin_register",
        "register",
        "wal_recover",
      ]
      def may_slow_command?(command)
        MAY_SLOW_COMMANDS.include?(command.name)
      end

      MAY_STREAM_OUTPUT_COMMANDS = [
        "dump",
        "logical_range_filter",
      ]
      def may_stream_output_command?(command)
        MAY_STREAM_OUTPUT_COMMANDS.include?(command.name)
      end
    end
  end
end
