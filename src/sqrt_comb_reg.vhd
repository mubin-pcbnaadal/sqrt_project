-------------------------------------------------------------------------------
-- Timing wrapper for Architecture 3 (used ONLY in Quartus as top-level)
--   A purely combinational circuit has no register-to-register path, so
--   the Timing Analyzer cannot give an Fmax for it. This wrapper puts one
--   register before and one register after sqrt_comb:
--       A -> [reg] -> sqrt_comb -> [reg] -> Result
--   The reported Fmax then measures the full combinational delay of
--   sqrt_comb:  t_comb  ~=  1 / Fmax.
--   Subtract the 64 + 32 wrapper registers when reporting resources.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;

entity sqrt_comb_reg is
  generic (
    n : positive := 32
  );
  port (
    clk    : in  std_logic;
    reset  : in  std_logic;
    A      : in  std_logic_vector(2*n-1 downto 0);
    Result : out std_logic_vector(n-1 downto 0)
  );
end entity sqrt_comb_reg;

architecture structural of sqrt_comb_reg is
  signal A_reg      : std_logic_vector(2*n-1 downto 0);
  signal Result_comb: std_logic_vector(n-1 downto 0);
begin

  comb : entity work.sqrt_comb
    generic map (n => n)
    port map (A => A_reg, Result => Result_comb);

  process (clk, reset)
  begin
    if reset = '1' then
      A_reg  <= (others => '0');
      Result <= (others => '0');
    elsif rising_edge(clk) then
      A_reg  <= A;
      Result <= Result_comb;
    end if;
  end process;

end architecture structural;
