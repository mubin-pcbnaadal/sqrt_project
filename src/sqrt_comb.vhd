-------------------------------------------------------------------------------
-- Architecture 3 : combinational integer square root (non-restoring)
--   Result = floor( sqrt(A) ),  A on 2n bits, Result on n bits
--   Based on Architecture 2: the n iterations of the for loop are
--   unrolled by synthesis into n cascaded add/sub stages.
--   No clock, no FSM: Result follows A after the propagation delay.
--   Behavioral description, one single (combinational) process.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity sqrt_comb is
  generic (
    n : positive := 32
  );
  port (
    A      : in  std_logic_vector(2*n-1 downto 0);
    Result : out std_logic_vector(n-1 downto 0)
  );
end entity sqrt_comb;

architecture behavioral of sqrt_comb is
begin

  process (A)
    variable D       : unsigned(2*n-1 downto 0);
    variable R       : signed(n+1 downto 0);
    variable Z       : unsigned(n-1 downto 0);
    variable R_shift : signed(n+1 downto 0);
    variable R_new   : signed(n+1 downto 0);
  begin
    D := unsigned(A);                       -- D = A
    R := (others => '0');                   -- R = 0
    Z := (others => '0');                   -- Z = 0

    for i in n-1 downto 0 loop              -- unrolled into n stages
      R_shift := R(n-1 downto 0) & signed(D(2*n-1 downto 2*n-2));  -- R*4 + D/2**(2n-2)
      if R(R'high) = '0' then               -- R >= 0
        R_new := R_shift - signed(Z & "01");                       -- - (4Z+1)
      else                                  -- R < 0
        R_new := R_shift + signed(Z & "11");                       -- + (4Z+3)
      end if;
      R := R_new;
      Z := Z(n-2 downto 0) & (not R_new(R_new'high));              -- Z = 2Z + (R>=0)
      D := D(2*n-3 downto 0) & "00";                               -- D = D*4
    end loop;

    Result <= std_logic_vector(Z);
  end process;

end architecture behavioral;
