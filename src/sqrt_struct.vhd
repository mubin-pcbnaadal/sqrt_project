-------------------------------------------------------------------------------
-- Architecture 5 : structural integer square root (non-restoring)  -- version 2
--   Result = floor( sqrt(A) ),  A on 2n bits, Result on n bits
--   Datapath built from elementary blocks (struct_blocks.vhd) with only
--   ONE arithmetic block (a plain adder), controlled by an FSM
--   (struct_control.vhd). One iteration per clock: n + 1 cycles.
--
-- Non-restoring iteration (s = sign of R, s = '1' when R < 0):
--   s = '0' : R_new = 4R + dd - (4Z+1)
--   s = '1' : R_new = 4R + dd + (4Z+3)
--
-- Speed trick: instead of Z the datapath stores  Y = Z xor s  (every bit).
--   s = '0' : Y = Z     -> not(Y) & "11" = not(4Z+1) + 1 = -(4Z+1)
--   s = '1' : Y = not Z -> not(Y) & "11" = 4Z+3
--   so in BOTH cases :  R_new = R_shift + ( not(Y) & "11" )
--   The adder never has to switch between add and subtract: it is a plain
--   adder, exactly like the fixed adders the tool builds for Architecture 2.
--
-- Y update (s_new = sign of R_new, new root bit = not s_new):
--   Z_next = 2Z + not s_new ,  Y_next = Z_next xor s_new
--   =>  Y_next = ( Y(n-2..0) xor (s xor s_new) ) & '1'
-- Result: Z = Y xor s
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
  signal Y_q     : std_logic_vector(n-1 downto 0);        -- Y = Z xor s
  signal s, s_new: std_logic;                             -- signs of R and R_new
  signal R_shift : std_logic_vector(n+1 downto 0);        -- adder input a
  signal op      : std_logic_vector(n+1 downto 0);        -- adder input b
  signal R_new   : std_logic_vector(n+1 downto 0);        -- adder output
  signal t       : std_logic;                             -- sign change -> invert Y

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
  -- D shifts on EVERY clock (shift = '1') except when A is loaded.
  -- Its value is only used in COMPUTE, so shifting in IDLE/DONE is harmless,
  -- and each D bit becomes a simple 2:1 multiplexer (load A / shift) with no
  -- hold path: one logic level, and no dependence on the 'iter' signal.
  reg_D : entity work.shreg_load2                         -- D : load A, then D = D*4
    generic map (w => 2*n)
    port map (
      clk   => clk,
      reset => reset,
      load  => load,
      shift => '1',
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

  reg_Y : entity work.shreg_inv1                          -- Y : clear, then shift/invert
    generic map (w => n)
    port map (
      clk   => clk,
      reset => reset,
      clr   => load,
      shift => iter,
      t     => t,
      q     => Y_q
    );

  ---------------------------------------------------------------------------
  -- datapath : wiring and the single adder
  ---------------------------------------------------------------------------
  s       <= R_q(n+1);                                    -- sign of R
  R_shift <= R_q(n-1 downto 0) & D_q(2*n-1 downto 2*n-2); -- 4R + next 2 bits of A
  op      <= (not Y_q) & "11";                            -- -(4Z+1) or 4Z+3

  alu : entity work.adder                                 -- the ONLY arithmetic block
    generic map (w => n+2)
    port map (
      a => R_shift,
      b => op,
      s => R_new
    );

  s_new  <= R_new(n+1);                                   -- sign of the new R
  t      <= s xor s_new;                                  -- Y must be re-encoded
  Result <= Y_q xor (Y_q'range => s);                     -- Z = Y xor s

end architecture structural;
