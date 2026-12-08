-------------------------------------------------------------------------------
-- Testbench for Architecture 1 (sqrt_newton), n = 32
--   Runs, in a single simulation, the successive computations of
--   A = 0, 1, 7, 15, 512, 5499030, 1194877489  (+ 2**64-1 and the Newton worst case)
--   using the start / finished handshake, and checks every result.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_sqrt_newton is
end entity tb_sqrt_newton;

architecture sim of tb_sqrt_newton is

  constant n          : positive := 32;
  constant CLK_PERIOD : time     := 10 ns;

  signal clk      : std_logic := '0';
  signal reset    : std_logic := '1';
  signal start    : std_logic := '0';
  signal A        : std_logic_vector(2*n-1 downto 0) := (others => '0');
  signal Result   : std_logic_vector(n-1 downto 0);
  signal finished : std_logic;

  signal sim_done : boolean := false;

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
      -- long division of x by 10, one bit at a time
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

  -- test vectors : A and expected floor(sqrt(A))
  type int_array is array (natural range <>) of natural;
  constant A_VALUES   : int_array := (0, 1, 7, 15, 512, 5499030, 1194877489);
  constant SQRT_VALUES: int_array := (0, 1, 2,  3,  22,    2345,      34567);

begin

  -- Device Under Test
  dut : entity work.sqrt_newton
    generic map (n => n)
    port map (
      clk      => clk,
      reset    => reset,
      start    => start,
      A        => A,
      Result   => Result,
      finished => finished
    );

  -- Clock generation
  clk <= not clk after CLK_PERIOD/2 when not sim_done else '0';

  -- Stimuli and checking
  stim : process

    -- one complete computation with the microprocessor handshake
    procedure compute (a_val    : in std_logic_vector(2*n-1 downto 0);
                       expected : in unsigned(n-1 downto 0)) is
      variable cycles : natural := 0;
    begin
      A     <= a_val;
      start <= '1';
      wait until rising_edge(clk);
      while finished /= '1' loop
        wait until rising_edge(clk);
        cycles := cycles + 1;
      end loop;
      -- result is read by the "microprocessor"
      assert unsigned(Result) = expected
        report "ERROR : sqrt(" & to_dec(unsigned(a_val)) &
               ") gave " & to_dec(unsigned(Result)) &
               ", expected " & to_dec(expected)
        severity error;
      report "A = " & to_dec(unsigned(a_val)) &
             "  ->  Result = " & to_dec(unsigned(Result)) &
             "   (" & integer'image(cycles) & " clock cycles)";
      -- release start, wait for finished to drop
      start <= '0';
      wait until rising_edge(clk);
      while finished /= '0' loop
        wait until rising_edge(clk);
      end loop;
      wait until rising_edge(clk);
    end procedure;

  begin
    -- reset
    reset <= '1';
    wait for 3*CLK_PERIOD;
    wait until rising_edge(clk);
    reset <= '0';
    wait until rising_edge(clk);

    -- the 7 required values, in a single simulation
    for k in A_VALUES'range loop
      compute(std_logic_vector(to_unsigned(A_VALUES(k), 2*n)),
              to_unsigned(SQRT_VALUES(k), n));
    end loop;

    -- extra test : A = 2**64 - 1  ->  2**32 - 1  (largest input)
    compute((others => '1'), (others => '1'));

    -- extra test : worst case for Newton (7 iterations -> 8 clock cycles)
    --   A = 1160772457200947787 = x"101BE4665885124B" -> 1077391505 = x"4037B091"
    compute(x"101BE4665885124B", x"4037B091");

    report "=== Simulation finished ===";
    sim_done <= true;
    wait;
  end process;

end architecture sim;
