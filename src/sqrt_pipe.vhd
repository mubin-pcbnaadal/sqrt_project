-------------------------------------------------------------------------------
-- Architecture 4 : pipelined integer square root (non-restoring)
--   Result = floor( sqrt(A) ),  A on 2n bits, Result on n bits
--   Architecture 3 (combinational, n unrolled stages) with a register
--   bank after every stage -> n-stage pipeline.
--     * latency    : n clock cycles (A applied before edge k -> Result valid after edge k+n-1)
--     * throughput : one new A accepted, and one Result produced, every clock cycle
--   Behavioral description, one single (clocked) process.
--
-- Interface (same ports as the sequential architectures):
--   start    = "input valid"  : A is a new operand to compute (can be 1 on every clock)
--   finished = "output valid" : Result is the square root of the A that entered
--                               the pipeline n clock cycles earlier
--   The valid bit travels through the pipeline together with the data.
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
  signal Rp : r_array;                      -- partial remainder
  signal Zp : z_array;                      -- partial root
  signal Vp : std_logic_vector(1 to n);     -- valid bits

begin

  process (clk, reset)
    variable D       : unsigned(2*n-1 downto 0);
    variable R       : signed(n+1 downto 0);
    variable Z       : unsigned(n-1 downto 0);
    variable V       : std_logic;
    variable R_shift : signed(n+1 downto 0);
    variable R_new   : signed(n+1 downto 0);
  begin
    if reset = '1' then
      Vp <= (others => '0');                -- only the valid bits need a reset

    elsif rising_edge(clk) then
      for i in 0 to n-1 loop                -- stage i+1 : one iteration of the loop
        -- inputs of the stage
        if i = 0 then                       -- first stage : D = A, R = 0, Z = 0
          D := unsigned(A);
          R := (others => '0');
          Z := (others => '0');
          V := start;
        else                                -- other stages : registers of the previous stage
          D := Dp(i);
          R := Rp(i);
          Z := Zp(i);
          V := Vp(i);
        end if;

        -- one non-restoring iteration (same as Architectures 2 and 3)
        R_shift := R(n-1 downto 0) & signed(D(2*n-1 downto 2*n-2));  -- R*4 + D/2**(2n-2)
        if R(R'high) = '0' then             -- R >= 0
          R_new := R_shift - signed(unsigned'(Z & "01"));                       -- - (4Z+1)
        else                                -- R < 0
          R_new := R_shift + signed(unsigned'(Z & "11"));                       -- + (4Z+3)
        end if;

        -- pipeline registers of stage i+1
        Rp(i+1) <= R_new;
        Zp(i+1) <= Z(n-2 downto 0) & (not R_new(R_new'high));        -- Z = 2Z + (R>=0)
        Dp(i+1) <= D(2*n-3 downto 0) & "00";                         -- D = D*4
        Vp(i+1) <= V;
      end loop;
    end if;
  end process;

  Result   <= std_logic_vector(Zp(n));
  finished <= Vp(n);

end architecture behavioral;
