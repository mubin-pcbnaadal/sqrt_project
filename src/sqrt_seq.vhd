-------------------------------------------------------------------------------
-- Architecture 2 : sequential non-restoring integer square root
--   Result = floor( sqrt(A) ),  A on 2n bits, Result on n bits
--   One iteration of the for loop per clock cycle (n iterations).
--   Behavioral description, one single process.
--
-- Algorithm rewritten for hardware:
--   D / 2**(2n-2)  -> the 2 MSBs of D
--   D * 4          -> D shifted left by 2
--   R * 4 + D/...  -> R shifted left by 2, with the 2 MSBs of D appended
--   4*Z + 1        -> Z & "01"
--   4*Z + 3        -> Z & "11"
--   Z = 2*Z + bit  -> Z shifted left by 1, new bit = not(sign of new R)
--
-- Handshake (coprocessor):
--   start = '1'          -> operands loaded, computation starts
--   finished = '1'       -> Result is valid (stays valid while start = '1')
--   start back to '0'    -> finished returns to '0', ready for a new A
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity sqrt_seq is
  generic (
    n : positive := 32
  );
  port (
    clk      : in  std_logic;
    reset    : in  std_logic;                              -- asynchronous, active high
    start    : in  std_logic;
    A        : in  std_logic_vector(2*n-1 downto 0);
    Result   : out std_logic_vector(n-1 downto 0);
    finished : out std_logic
  );
end entity sqrt_seq;

architecture behavioral of sqrt_seq is

  type state_t is (IDLE, COMPUTE, DONE);
  signal state : state_t;

  signal D     : unsigned(2*n-1 downto 0);   -- shifted copy of A
  signal R     : signed(n+1 downto 0);       -- partial remainder (n+2 bits, signed)
  signal Z     : unsigned(n-1 downto 0);     -- partial root
  signal cnt   : natural range 0 to n-1;     -- iteration counter
  signal fin   : std_logic;

begin

  process (clk, reset)
    variable R_shift : signed(n+1 downto 0);
    variable R_new   : signed(n+1 downto 0);
  begin
    if reset = '1' then
      state <= IDLE;
      D     <= (others => '0');
      R     <= (others => '0');
      Z     <= (others => '0');
      cnt   <= 0;
      fin   <= '0';

    elsif rising_edge(clk) then
      case state is

        when IDLE =>
          fin <= '0';
          if start = '1' then
            D     <= unsigned(A);           -- D = A
            R     <= (others => '0');       -- R = 0
            Z     <= (others => '0');       -- Z = 0
            cnt   <= 0;
            state <= COMPUTE;
          end if;

        when COMPUTE =>                     -- one loop iteration per clock
          -- R*4 + D/2**(2n-2)
          R_shift := R(n-1 downto 0) & signed(D(2*n-1 downto 2*n-2));
          if R(R'high) = '0' then           -- R >= 0
            R_new := R_shift - signed(Z & "01");   -- - (4Z+1)
          else                              -- R < 0
            R_new := R_shift + signed(Z & "11");   -- + (4Z+3)
          end if;
          R <= R_new;
          Z <= Z(n-2 downto 0) & (not R_new(R_new'high));  -- Z = 2Z + (R>=0)
          D <= D(2*n-3 downto 0) & "00";                    -- D = D*4

          if cnt = n-1 then                 -- last iteration
            fin   <= '1';                   -- Result valid at the same edge
            state <= DONE;
          else
            cnt <= cnt + 1;
          end if;

        when DONE =>                        -- hold Result until start goes low
          if start = '0' then
            fin   <= '0';
            state <= IDLE;
          end if;

      end case;
    end if;
  end process;

  Result   <= std_logic_vector(Z);
  finished <= fin;

end architecture behavioral;
