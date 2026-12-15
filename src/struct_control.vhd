-------------------------------------------------------------------------------
-- Architecture 5 : control unit (FSM) of the structural square root
--   States : IDLE -> COMPUTE (n clock cycles) -> DONE -> IDLE
--   Outputs to the datapath:
--     load  : load D with A, clear R and Z           (IDLE and start = '1')
--     iter  : perform one iteration (shift D, update R, shift Z)  (COMPUTE)
--     finished : result valid                         (DONE)
--   The iteration counter is part of the control unit (it is not a datapath
--   arithmetic operator): a log2(n)-bit down-counter that counts the
--   remaining iterations.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;

entity struct_control is
  generic (n : positive := 32);
  port (
    clk      : in  std_logic;
    reset    : in  std_logic;
    start    : in  std_logic;
    load     : out std_logic;
    iter     : out std_logic;
    finished : out std_logic
  );
end entity struct_control;

architecture fsm of struct_control is
  type state_t is (IDLE, COMPUTE, DONE);
  signal state : state_t;
  signal cnt   : natural range 0 to n-1;           -- remaining iterations - 1
begin

  -- state register and counter
  process (clk, reset)
  begin
    if reset = '1' then
      state <= IDLE;
      cnt   <= 0;
    elsif rising_edge(clk) then
      case state is
        when IDLE =>
          if start = '1' then
            cnt   <= n-1;
            state <= COMPUTE;
          end if;
        when COMPUTE =>
          if cnt = 0 then
            state <= DONE;                   -- the n-th iteration happens on this edge
          else
            cnt <= cnt - 1;
          end if;
        when DONE =>
          if start = '0' then
            state <= IDLE;
          end if;
      end case;
    end if;
  end process;

  -- outputs (decoded from the state)
  load     <= '1' when state = IDLE and start = '1' else '0';
  iter     <= '1' when state = COMPUTE else '0';
  finished <= '1' when state = DONE else '0';

end architecture fsm;
