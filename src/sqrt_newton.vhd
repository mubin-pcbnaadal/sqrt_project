-------------------------------------------------------------------------------
-- Architecture 1 : sequential integer square root, Newton's method
--   Result = floor( sqrt(A) ),  A on 2n bits, Result on n bits
--   One Newton iteration per clock cycle.
--   Behavioral description, one single process, 3 states.
--
-- Newton iteration for f(x) = x^2 - A :
--     x(k+1) = ( x(k) + A / x(k) ) / 2        (integer division)
--
-- Initial guess x0 = 2**k - 1 with k = ceil( bitlength(A) / 2 )
--   * always >= floor(sqrt(A))  (because A < 2**(2k))
--   * always fits on n bits     (k <= n)
--   * within a factor 2 of sqrt(A) -> fast convergence
--   With x0 above the root, the sequence decreases to floor(sqrt(A)).
--
-- Stop rule: stop when x(k+1) >= x(k); the result is x(k).
--   (The handout rule "two equal consecutive results" never stops for
--    some A, e.g. A = 15 oscillates 3 <-> 4. This rule always stops.)
--
-- Worst case (n = 32): 7 iterations -> 8 clock cycles (1 load + 7).
-- A = 0 is handled in the load cycle (no division by zero).
--
-- Handshake: start = '1' -> compute ; finished = '1' -> Result valid ;
--            start back to '0' -> finished = '0', ready for a new A.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity sqrt_newton is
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
end entity sqrt_newton;

architecture behavioral of sqrt_newton is

  type state_t is (IDLE, COMPUTE, DONE);
  signal state : state_t;

  signal Areg  : unsigned(2*n-1 downto 0);   -- copy of A
  signal x     : unsigned(n-1 downto 0);     -- current Newton estimate
  signal fin   : std_logic;

begin

  process (clk, reset)
    variable msb   : natural range 0 to 2*n-1;   -- position of the leading '1' of A
    variable k     : natural range 0 to n;       -- number of bits of the initial guess
    variable x0    : unsigned(n-1 downto 0);
    variable q     : unsigned(2*n-1 downto 0);   -- A / x
    variable s     : unsigned(2*n downto 0);     -- x + A / x
    variable y     : unsigned(2*n-1 downto 0);   -- (x + A / x) / 2
  begin
    if reset = '1' then
      state <= IDLE;
      Areg  <= (others => '0');
      x     <= (others => '0');
      fin   <= '0';

    elsif rising_edge(clk) then
      case state is

        -----------------------------------------------------------------
        when IDLE =>                        -- wait for start, load, initial guess
          fin <= '0';
          if start = '1' then
            Areg <= unsigned(A);
            if unsigned(A) = 0 then         -- sqrt(0) = 0, no division needed
              x     <= (others => '0');
              fin   <= '1';
              state <= DONE;
            else
              -- leading-one detection
              msb := 0;
              for i in 0 to 2*n-1 loop
                if A(i) = '1' then
                  msb := i;
                end if;
              end loop;
              -- k = ceil( (msb+1) / 2 ),  x0 = 2**k - 1
              k := (msb + 2) / 2;
              for i in 0 to n-1 loop
                if i < k then
                  x0(i) := '1';
                else
                  x0(i) := '0';
                end if;
              end loop;
              x     <= x0;
              state <= COMPUTE;
            end if;
          end if;

        -----------------------------------------------------------------
        when COMPUTE =>                     -- one Newton iteration per clock
          q := Areg / resize(x, 2*n);
          s := resize(x, 2*n+1) + resize(q, 2*n+1);
          y := s(2*n downto 1);             -- divide by 2
          if y >= resize(x, 2*n) then       -- no more decrease: x = floor(sqrt(A))
            fin   <= '1';
            state <= DONE;
          else
            x <= y(n-1 downto 0);
          end if;

        -----------------------------------------------------------------
        when DONE =>                        -- hold Result until start goes low
          if start = '0' then
            fin   <= '0';
            state <= IDLE;
          end if;

      end case;
    end if;
  end process;

  Result   <= std_logic_vector(x);
  finished <= fin;

end architecture behavioral;
