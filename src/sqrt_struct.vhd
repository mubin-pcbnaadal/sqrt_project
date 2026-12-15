-------------------------------------------------------------------------------
-- Architecture 5 : structural integer square root (non-restoring)
--   Result = floor( sqrt(A) ),  A on 2n bits, Result on n bits
--   Datapath built from elementary blocks (struct_blocks.vhd) with only
--   ONE arithmetic block (addsub), controlled by an FSM (struct_control.vhd).
--   One iteration per clock cycle: n + 1 cycles (1 load + n iterations).
--
-- Datapath (one iteration):
--   R_shift = R(n-1..0) & D(2n-1..2n-2)          -- R*4 + next 2 bits of A (wiring)
--   op      = Z & sign(R) & '1'                  -- 4Z+1 if R >= 0, 4Z+3 if R < 0 (wiring)
--   sub     = not sign(R)                        -- subtract if R >= 0, add if R < 0
--   R_new   = addsub(R_shift, op, sub)           -- the ONLY adder/subtracter
--   Z       = 2Z + not sign(R_new)               -- shift register, serial input
--   D       = D * 4                              -- shift register
--
-- Compile order: struct_blocks.vhd, struct_control.vhd, sqrt_struct.vhd
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;

entity sqrt_struct is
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
end entity sqrt_struct;

architecture structural of sqrt_struct is

  -- control signals
  signal load, iter : std_logic;

  -- datapath signals
  signal D_q     : std_logic_vector(2*n-1 downto 0);      -- D register output
  signal R_q     : std_logic_vector(n+1 downto 0);        -- R register output
  signal Z_q     : std_logic_vector(n-1 downto 0);        -- Z register output
  signal R_shift : std_logic_vector(n+1 downto 0);        -- adder input a
  signal op      : std_logic_vector(n+1 downto 0);        -- adder input b
  signal sub     : std_logic;                             -- adder mode
  signal R_new   : std_logic_vector(n+1 downto 0);        -- adder output
  signal z_bit   : std_logic;                             -- new result bit

begin

  ---------------------------------------------------------------------------
  -- control unit
  ---------------------------------------------------------------------------
  ctrl : entity work.struct_control
    generic map (n => n)
    port map (
      clk      => clk,
      reset    => reset,
      start    => start,
      load     => load,
      iter     => iter,
      finished => finished
    );

  ---------------------------------------------------------------------------
  -- datapath : registers
  ---------------------------------------------------------------------------
  reg_D : entity work.shreg_load2                         -- D : load A, then D = D*4
    generic map (w => 2*n)
    port map (
      clk   => clk,
      reset => reset,
      load  => load,
      shift => iter,
      d     => A,
      q     => D_q
    );

  reg_R : entity work.reg_clr_en                          -- R : clear, then R = R_new
    generic map (w => n+2)
    port map (
      clk   => clk,
      reset => reset,
      clr   => load,
      en    => iter,
      d     => R_new,
      q     => R_q
    );

  reg_Z : entity work.shreg_clr1                          -- Z : clear, then Z = 2Z + bit
    generic map (w => n)
    port map (
      clk    => clk,
      reset  => reset,
      clr    => load,
      shift  => iter,
      bit_in => z_bit,
      q      => Z_q
    );

  ---------------------------------------------------------------------------
  -- datapath : wiring (no logic) and the single adder/subtracter
  ---------------------------------------------------------------------------
  R_shift <= R_q(n-1 downto 0) & D_q(2*n-1 downto 2*n-2); -- R*4 + D/2**(2n-2)
  op      <= Z_q & R_q(n+1) & '1';                        -- 4Z+1 or 4Z+3
  sub     <= not R_q(n+1);                                -- R >= 0 -> subtract

  alu : entity work.addsub                                -- the ONLY arithmetic block
    generic map (w => n+2)
    port map (
      a   => R_shift,
      b   => op,
      sub => sub,
      s   => R_new
    );

  z_bit  <= not R_new(n+1);                               -- R_new >= 0 -> bit = 1
  Result <= Z_q;

end architecture structural;
