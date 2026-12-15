-------------------------------------------------------------------------------
-- Testbench for Architecture 4 (sqrt_pipe), n = 32
--   Specific pipeline test: a NEW value of A is applied on EVERY clock cycle.
--   The stream contains the required values
--     A = 0, 1, 7, 15, 512, 5499030, 1194877489
--   followed by extra values (largest input, edge cases, random values).
--   A checker compares every output with the expected result, in order,
--   and measures the latency (number of clock cycles from input to output).
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_sqrt_pipe is
end entity tb_sqrt_pipe;

architecture sim of tb_sqrt_pipe is

  constant n          : positive := 32;
  constant CLK_PERIOD : time     := 10 ns;

  signal clk      : std_logic := '0';
  signal reset    : std_logic := '1';
  signal start    : std_logic := '0';
  signal A        : std_logic_vector(2*n-1 downto 0) := (others => '0');
  signal Result   : std_logic_vector(n-1 downto 0);
  signal finished : std_logic;

  signal cycle    : natural := 0;           -- rising edges since the end of reset
  signal sim_done : boolean := false;

  -- test stream : A and expected floor(sqrt(A)) (computed exactly in advance)
  type vec_t is record
    a : std_logic_vector(63 downto 0);
    r : std_logic_vector(31 downto 0);
  end record;
  type vec_array is array (natural range <>) of vec_t;
  constant VECTORS : vec_array := (
    (x"0000000000000000", x"00000000"),  -- 0                    -> 0
    (x"0000000000000001", x"00000001"),  -- 1                    -> 1
    (x"0000000000000007", x"00000002"),  -- 7                    -> 2
    (x"000000000000000F", x"00000003"),  -- 15                   -> 3
    (x"0000000000000200", x"00000016"),  -- 512                  -> 22
    (x"000000000053E896", x"00000929"),  -- 5499030              -> 2345
    (x"0000000047386231", x"00008707"),  -- 1194877489           -> 34567
    (x"FFFFFFFFFFFFFFFF", x"FFFFFFFF"),  -- 2**64-1              -> 4294967295
    (x"101BE4665885124B", x"4037B091"),  -- 1160772457200947787  -> 1077391505
    (x"4000000000000000", x"80000000"),  -- 2**62                -> 2147483648
    (x"FFFFFFFFFFFFFFFE", x"FFFFFFFF"),  -- 2**64-2              -> 4294967295
    (x"FFFFFFFE00000001", x"FFFFFFFF"),  -- (2**32-1)**2         -> 4294967295
    (x"FFFFFFFE00000000", x"FFFFFFFE"),  -- (2**32-1)**2 - 1     -> 4294967294
    (x"51C9BC701E7EA419", x"90B2E30D"),  -- random               -> 2427642637
    (x"F38B2FFC80A4DF5A", x"F9B1B64B"),  -- random               -> 4189173323
    (x"A5AEC7978306D03B", x"CDF2D019"),  -- random               -> 3455242265
    (x"F3F49249DC28FF90", x"F9E7B643"),  -- random               -> 4192712259
    (x"E255ACCB1A466884", x"F0B5F50C")   -- random               -> 4038456588
  );
  constant NV : positive := VECTORS'length;

  type cyc_array is array (0 to NV-1) of natural;
  signal in_cycle : cyc_array := (others => 0);   -- clock cycle at which each A entered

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

  dut : entity work.sqrt_pipe
    generic map (n => n)
    port map (
      clk      => clk,
      reset    => reset,
      start    => start,
      A        => A,
      Result   => Result,
      finished => finished
    );

  clk <= not clk after CLK_PERIOD/2 when not sim_done else '0';

  -- cycle counter
  process (clk)
  begin
    if rising_edge(clk) and reset = '0' then
      cycle <= cycle + 1;
    end if;
  end process;

  -- stimuli : one new A on EVERY clock cycle (changed on the falling edge)
  stim : process
  begin
    reset <= '1';
    wait for 3*CLK_PERIOD;
    wait until falling_edge(clk);
    reset <= '0';
    wait until falling_edge(clk);

    for k in 0 to NV-1 loop
      A           <= VECTORS(k).a;
      start       <= '1';                   -- "input valid"
      in_cycle(k) <= cycle;                 -- sampled at the next rising edge
      wait until falling_edge(clk);
    end loop;

    start <= '0';                           -- no more inputs
    A     <= (others => '0');
    wait;
  end process;

  -- checker : every output, in order, sampled on the falling edge
  check : process
    variable k       : natural := 0;
    variable latency : natural;
    variable errors  : natural := 0;
  begin
    wait until reset = '0';
    while k < NV loop
      wait until falling_edge(clk);
      if finished = '1' then
        latency := cycle - in_cycle(k);
        if Result /= VECTORS(k).r then
          errors := errors + 1;
        end if;
        assert Result = VECTORS(k).r
          report "ERROR : sqrt(" & to_dec(unsigned(VECTORS(k).a)) & ") gave " &
                 to_dec(unsigned(Result)) & ", expected " & to_dec(unsigned(VECTORS(k).r))
          severity error;
        assert latency = n
          report "ERROR : latency " & integer'image(latency) & " instead of " & integer'image(n)
          severity error;
        report "A = " & to_dec(unsigned(VECTORS(k).a)) &
               "  ->  Result = " & to_dec(unsigned(Result)) &
               "   (latency " & integer'image(latency) & " cycles)";
        k := k + 1;
      end if;
    end loop;
    report "=== " & integer'image(NV) & " results received on " & integer'image(NV) &
           " consecutive clock cycles, " & integer'image(errors) & " error(s) ===";
    wait until falling_edge(clk);
    wait until falling_edge(clk);
    sim_done <= true;
    wait;
  end process;

end architecture sim;
