-------------------------------------------------------------------------------
-- Architecture 4 : pipelined integer square root (non-restoring)
--   Result = floor( sqrt(A) ),  A on 2n bits, Result on n bits
--   Architecture 3 (combinational, n unrolled stages) with a register
--   bank after every stage -> n-stage pipeline.
--     * latency    : n clock cycles
--     * throughput : one new A accepted, and one Result produced, every clock cycle
--   Behavioral description, one single (clocked) process.
--
-- Interface (same ports as the sequential architectures):
--   start    = "input valid"  : A is a new operand to compute (can be 1 on every clock)
--   finished = "output valid" : Result is the square root of the A that entered
--                               the pipeline n clock cycles earlier
--   The valid bit travels through the pipeline together with the data.
--
-- Hardware optimisations (version 2):
--   1. Each stage uses ONE adder/subtracter (a - b = a + not(b) + 1) instead of
--      an adder, a subtracter and a multiplexer.
--   2. Each stage is only as wide as it needs to be: after stage s (s = 0..n-1)
--      the remainder fits on s+3 bits (signed), so the adder of stage s is
--      s+3 bits wide instead of n+2. Early stages are tiny; only the last
--      stage is n+2 = 34 bits wide.
--   3. All pipeline registers have an asynchronous reset. Besides giving a
--      clean start, this prevents Quartus from replacing the register chains
--      by RAM-based shift registers (altshift_taps), which are slower.
--      The altera_attribute below asks for the same thing explicitly.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity sqrt_pipe is
  generic (
    n : positive := 32
  );
  port (
    clk      : in  std_logic;
    reset    : in  std_logic;                              -- asynchronous, active high
    start    : in  std_logic;                              -- input valid
    A        : in  std_logic_vector(2*n-1 downto 0);
    Result   : out std_logic_vector(n-1 downto 0);
    finished : out std_logic                               -- output valid
  );
end entity sqrt_pipe;

architecture behavioral of sqrt_pipe is

  -- pipeline registers: index i = output of stage i (1 .. n)
  type d_array is array (1 to n) of unsigned(2*n-1 downto 0);
  type r_array is array (1 to n) of signed(n+1 downto 0);
  type z_array is array (1 to n) of unsigned(n-1 downto 0);

  signal Dp : d_array;                      -- remaining bits of A
  signal Rp : r_array;                      -- partial remainder (sign-extended)
  signal Zp : z_array;                      -- partial root
  signal Vp : std_logic_vector(1 to n);     -- valid bits

  -- keep the pipeline in flip-flops (no RAM-based shift registers) - Quartus only
  attribute altera_attribute : string;
  attribute altera_attribute of Dp : signal is "-name AUTO_SHIFT_REGISTER_RECOGNITION OFF";
  attribute altera_attribute of Rp : signal is "-name AUTO_SHIFT_REGISTER_RECOGNITION OFF";
  attribute altera_attribute of Zp : signal is "-name AUTO_SHIFT_REGISTER_RECOGNITION OFF";

begin

  process (clk, reset)
    variable D     : unsigned(2*n-1 downto 0);
    variable R     : signed(n+1 downto 0);
    variable Z     : unsigned(n-1 downto 0);
    variable V     : std_logic;
    variable sgn   : std_logic;                    -- sign of the incoming remainder
    variable sub   : std_logic;                    -- 1 = subtract, 0 = add
    variable a_op  : unsigned(n+1 downto 0);       -- 4R + next 2 bits   (low w bits used)
    variable b_op  : unsigned(n+1 downto 0);       -- 4Z+1 or 4Z+3       (low w bits used)
    variable sum   : unsigned(n+2 downto 0);       -- adder result + 1   (low w+1 bits used)
    variable R_new : signed(n+1 downto 0);
  begin
    if reset = '1' then
      Dp <= (others => (others => '0'));
      Rp <= (others => (others => '0'));
      Zp <= (others => (others => '0'));
      Vp <= (others => '0');

    elsif rising_edge(clk) then
      for s in 0 to n-1 loop                -- stage s+1 : one non-restoring iteration
        -- inputs of the stage
        if s = 0 then                       -- first stage : D = A, R = 0, Z = 0
          D := unsigned(A);
          R := (others => '0');
          Z := (others => '0');
          V := start;
        else                                -- other stages : registers of the previous stage
          D := Dp(s);
          R := Rp(s);
          Z := Zp(s);
          V := Vp(s);
        end if;

        sgn := R(n+1);                      -- 0 : R >= 0,  1 : R < 0
        sub := not sgn;                     -- R >= 0 -> subtract (4Z+1), R < 0 -> add (4Z+3)

        -- width of this stage : w = s+3 bits (enough for the remainder after this step)
        --   a = 4R + next 2 bits of A                  (w bits, wires only)
        a_op(s+2 downto 0) := unsigned(R(s downto 0)) & D(2*n-1 downto 2*n-2);
        --   b = 4Z + (sign & 1) : 4Z+1 if R >= 0, 4Z+3 if R < 0   (w bits, wires only)
        b_op(s+2 downto 0) := '0' & Z(s-1 downto 0) & sgn & '1';
        --   conditional inversion of b for the subtraction
        for k in 0 to s+2 loop
          b_op(k) := b_op(k) xor sub;
        end loop;
        --   ONE adder : a + (b xor sub) + sub, the "+ sub" entering as an extra LSB
        sum(s+3 downto 0) := (a_op(s+2 downto 0) & '1') + (b_op(s+2 downto 0) & sub);
        --   new remainder (w bits) sign-extended to the register width
        R_new := resize(signed(sum(s+3 downto 1)), n+2);

        -- pipeline registers of stage s+1
        Rp(s+1) <= R_new;
        Zp(s+1) <= Z(n-2 downto 0) & (not R_new(n+1));               -- Z = 2Z + (R_new >= 0)
        Dp(s+1) <= D(2*n-3 downto 0) & "00";                         -- D = D*4
        Vp(s+1) <= V;
      end loop;
    end if;
  end process;

  Result   <= std_logic_vector(Zp(n));
  finished <= Vp(n);

end architecture behavioral;
