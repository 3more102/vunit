-- This Source Code Form is subject to the terms of the Mozilla Public
-- License, v. 2.0. If a copy of the MPL was not distributed with this file,
-- You can obtain one at http://mozilla.org/MPL/2.0/.
--
-- Copyright (c) 2014-2026, Lars Asplund lars.anders.asplund@gmail.com

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std_unsigned.all;

context work.vunit_context;
context work.com_context;
use work.axi_stream_pkg.all;
use work.sync_pkg.all;

entity tb_axi_stream_partial_byte is
  generic (
    runner_cfg : string;
    data_width : positive := 4
  );
end entity;

architecture tb of tb_axi_stream_partial_byte is
  constant stream_master : axi_stream_master_t := new_axi_stream_master(data_length => data_width);
  constant stream_slave : axi_stream_slave_t := new_axi_stream_slave(data_length => data_width);
  signal clk : std_logic := '0';
  signal valid, ready, last : std_logic;
  signal data : std_logic_vector(data_width - 1 downto 0);
  signal keep, strb : std_logic_vector(data_width / 8 - 1 downto 0);
begin
  clk <= not clk after 5 ns;

  main : process
    constant mock_logger : logger_t := get_logger("check");
    variable sent, expected : std_logic_vector(data'range);
    variable keep_v, strb_v : std_logic_vector(keep'range);
  begin
    test_runner_setup(runner, runner_cfg);
    while test_suite loop
      if run("detect unmasked bit errors") then
        for blocking in boolean range false to true loop
          for bit_idx in data'range loop
            sent := (others => '0');
            expected := sent;
            expected(bit_idx) := '1';
            push_axi_stream(net, stream_master, sent, tlast => '1');
            wait until rising_edge(clk) and valid = '1';
            mock(mock_logger, error);
            check_axi_stream(net, stream_slave, expected, msg => "single bit", blocking => blocking);
            wait_until_idle(net, as_sync(stream_slave));
            check_only_log(mock_logger, "TDATA mismatch, single bit - Got " &
              to_nibble_string(sent) & " (0). Expected " &
              to_nibble_string(expected) & " (" & to_string(to_integer(expected)) & ").", error);
            unmock(mock_logger);
          end loop;
        end loop;
      elsif run("respect masks on complete bytes") then
        if keep'length > 0 then
          for blocking in boolean range false to true loop
            for mask_keep in boolean range false to true loop
              keep_v := (others => '1');
              strb_v := (others => '1');
              if mask_keep then
                keep_v(0) := '0';
              end if;
              strb_v(0) := '0';
              sent := (others => '0');
              expected := sent;
              expected(7 downto 0) := (others => '1');
              push_axi_stream(net, stream_master, sent, tkeep => keep_v, tstrb => strb_v);
              check_axi_stream(
                net, stream_slave, expected, tkeep => keep_v, tstrb => strb_v, blocking => blocking
              );
              wait_until_idle(net, as_sync(stream_slave));
            end loop;
          end loop;
        end if;
      elsif run("detect partial byte when complete bytes masked") then
        if data_width mod 8 /= 0 then
          for blocking in boolean range false to true loop
            sent := (others => '0');
            expected := sent;
            expected(expected'high) := '1';
            keep_v := (others => '0');
            strb_v := (others => '0');
            push_axi_stream(net, stream_master, sent, tkeep => keep_v, tstrb => strb_v);
            wait until rising_edge(clk) and valid = '1';
            mock(mock_logger, error);
            check_axi_stream(
              net, stream_slave, expected, tkeep => keep_v, tstrb => strb_v,
              msg => "partial byte", blocking => blocking
            );
            wait_until_idle(net, as_sync(stream_slave));
            check_only_log(mock_logger, "TDATA mismatch, partial byte - Got " &
              to_nibble_string(sent) & " (0). Expected " &
              to_nibble_string(expected) & " (" & to_string(to_integer(expected)) & ").", error);
            unmock(mock_logger);
          end loop;
        end if;
      end if;
    end loop;
    test_runner_cleanup(runner);
  end process;

  i_master : entity work.axi_stream_master
    generic map (master => stream_master)
    port map (aclk => clk, tvalid => valid, tready => ready, tdata => data,
              tlast => last, tkeep => keep, tstrb => strb);

  i_slave : entity work.axi_stream_slave
    generic map (slave => stream_slave)
    port map (aclk => clk, tvalid => valid, tready => ready, tdata => data,
              tlast => last, tkeep => keep, tstrb => strb);

  test_runner_watchdog(runner, 100 us);
end architecture;
