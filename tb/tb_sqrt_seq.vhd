-------------------------------------------------------------------------------
-- Testbench for Architecture 2 (sqrt_seq), n = 32
--   Runs, in a single simulation, the successive computations of
--   A = 0, 1, 7, 15, 512, 5499030, 1194877489  (+ 2**64-1 as extra worst case)
--   using the start / finished handshake, and checks every result.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_sqrt_seq is
end entity tb_sqrt_seq;

architecture sim of tb_sqrt_seq is

  constant n          : positive := 32;
  constant CLK_PERIOD : time     := 10 ns;

  signal clk      : std_logic := '0';
  signal reset    : std_logic := '1';
  signal start    : std_logic := '0';
  signal A        : std_logic_vector(2*n-1 downto 0) := (others => '0');
  signal Result   : std_logic_vector(n-1 downto 0);
  signal finished : std_logic;

  signal sim_done : boolean := false;

  -- test vectors : A and expected floor(sqrt(A))
  type int_array is array (natural range <>) of natural;
  constant A_VALUES   : int_array := (0, 1, 7, 15, 512, 5499030, 1194877489);
  constant SQRT_VALUES: int_array := (0, 1, 2,  3,  22,    2345,      34567);

begin

  -- Device Under Test
  dut : entity work.sqrt_seq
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
        report "ERROR : sqrt(" & integer'image(to_integer(unsigned(a_val(30 downto 0)))) &
               ") gave " & integer'image(to_integer(unsigned(Result(30 downto 0)))) &
               ", expected " & integer'image(to_integer(expected(30 downto 0)))
        severity error;
      report "A = " & integer'image(to_integer(unsigned(a_val(30 downto 0)))) &
             "  ->  Result = " & integer'image(to_integer(unsigned(Result(30 downto 0)))) &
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

    -- extra worst case : A = 2**64 - 1  ->  2**32 - 1
    compute((others => '1'), (others => '1'));
    report "Extra test A = 2**64-1 checked on all 32 bits (the line above prints only the 31 LSBs)";

    report "=== Simulation finished ===";
    sim_done <= true;
    wait;
  end process;

end architecture sim;
