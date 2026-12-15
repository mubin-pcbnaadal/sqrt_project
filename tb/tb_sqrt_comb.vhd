-------------------------------------------------------------------------------
-- Testbench for Architecture 3 (sqrt_comb), n = 32
--   Combinational circuit: no clock, no start/finished.
--   A new value is applied every 20 ns and Result is checked after 10 ns.
--   A = 0, 1, 7, 15, 512, 5499030, 1194877489 (+ 2**64-1) in one simulation.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_sqrt_comb is
end entity tb_sqrt_comb;

architecture sim of tb_sqrt_comb is

  constant n : positive := 32;

  signal A      : std_logic_vector(2*n-1 downto 0) := (others => '0');
  signal Result : std_logic_vector(n-1 downto 0);

  type int_array is array (natural range <>) of natural;
  constant A_VALUES    : int_array := (0, 1, 7, 15, 512, 5499030, 1194877489);
  constant SQRT_VALUES : int_array := (0, 1, 2,  3,  22,    2345,      34567);

  -- decimal string of an unsigned of any width (for readable reports)
  function to_dec (v : unsigned) return string is
    variable x      : unsigned(v'length-1 downto 0) := v;
    variable digits : string(1 to 25) := (others => ' ');
    variable pos    : natural := 25;
    variable rem10  : natural;
    variable q      : unsigned(v'length-1 downto 0);
  begin
    if x = 0 then
      return "0";
    end if;
    while x /= 0 loop
      q     := (others => '0');
      rem10 := 0;
      for i in x'range loop
        rem10 := rem10 * 2;
        if x(i) = '1' then
          rem10 := rem10 + 1;
        end if;
        if rem10 >= 10 then
          rem10 := rem10 - 10;
          q(i)  := '1';
        end if;
      end loop;
      digits(pos) := character'val(character'pos('0') + rem10);
      pos := pos - 1;
      x   := q;
    end loop;
    return digits(pos+1 to 25);
  end function;

begin

  dut : entity work.sqrt_comb
    generic map (n => n)
    port map (A => A, Result => Result);

  stim : process
    procedure check (a_val    : in std_logic_vector(2*n-1 downto 0);
                     expected : in unsigned(n-1 downto 0)) is
    begin
      A <= a_val;
      wait for 10 ns;                       -- let the logic settle
      assert unsigned(Result) = expected
        report "ERROR : sqrt(" & to_dec(unsigned(a_val)) & ") gave " &
               to_dec(unsigned(Result)) & ", expected " & to_dec(expected)
        severity error;
      report "A = " & to_dec(unsigned(a_val)) &
             "  ->  Result = " & to_dec(unsigned(Result));
      wait for 10 ns;
    end procedure;
  begin
    wait for 10 ns;
    for k in A_VALUES'range loop
      check(std_logic_vector(to_unsigned(A_VALUES(k), 2*n)),
            to_unsigned(SQRT_VALUES(k), n));
    end loop;
    check((others => '1'), (others => '1'));   -- extra : 2**64-1 -> 2**32-1
    report "=== Simulation finished ===";
    wait;
  end process;

end architecture sim;
