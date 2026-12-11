--====================================
--Floating Point Multiplier
--Input : A, B
--Output : result
--====================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity fp_mul is
	port(
		a_i : in std_logic_vector(31 downto 0);
		b_i : in std_logic_vector(31 downto 0);
		result_o : out std_logic_vector(63 downto 0);
		is_nan_o : out std_logic;
		is_inf_o : out std_logic;
		is_zero_o : out std_logic
	);
end entity fp_mul;

architecture rtl of fp_mul is
	constant NAN_C: std_logic_vector(63 downto 0):= x"7FF8000000000000";
	
	---------- hasil unpack ------------
	signal sa, sb : std_logic; -- sign
	signal ea, eb : unsigned(7 downto 0); -- eksponen awal
	signal fa, fb : unsigned(22 downto 0); -- fraction awal
	signal ma, mb : unsigned(23 downto 0); -- mantissa + hidden bit
	signal ea_eff, eb_eff : unsigned(7 downto 0); -- eksponen efektif
	
	---------- hasil special case -------
	signal a_zero, b_zero : std_logic;
	signal a_inf, b_inf : std_logic;
	signal a_nan, b_nan : std_logic;
	signal res_nan, res_inf, res_zero : std_logic;
	
	---------- jalur perhitungan ---------
	signal s : std_logic; -- sign hasil
	signal e_sum : unsigned(10 downto 0); -- keluaran eksponen adder
	signal prod : unsigned(47 downto 0); -- keluaran multiplier
	signal p : integer range 0 to 47; -- keluaran leading one
	signal shifted : unsigned (47 downto 0); -- p setelah digeser
	signal m : unsigned (51 downto 0); -- mantissa double
	signal e_out : unsigned (10 downto 0); -- eksponen double
	signal packed : std_logic_vector(63 downto 0); -- keluaran pack
	signal inf_val, zero_val: std_logic_vector(63 downto 0);
	
begin

	-- ===============================================
	-- 1. UNPACK : pisah S, E, M dan tambah hidden bit
	-- ===============================================
	
	sa <= a_i (31);
	sb <= b_i (31);
	ea <= unsigned(a_i(30 downto 23));
	eb <= unsigned(b_i(30 downto 23));
	fa <= unsigned(a_i(22 downto 0));
	fb <= unsigned (b_i(22 downto 0));
	
	-- hidden bit = 1 bilangan normal, 0 denormal
	ma <= ('1' & fa) when ea /=0 else ('0' & fa);
	mb <= ('1' & fb) when eb /=0 else ('0' & fb);
	
	-- eksponen efektif --
	ea_eff <= to_unsigned(1, 8) when ea = 0 else ea;
	eb_eff <= to_unsigned(1, 8) when eb = 0 else eb;
	
	-- =================================================
	-- 2. Special Case Detector
	-- =================================================
  a_zero <= '1' when (ea = 0 and fa = 0) else '0';
  b_zero <= '1' when (eb = 0 and fb = 0) else '0';
  a_inf <= '1' when (ea = 255 and fa = 0) else '0';
  b_inf <= '1' when (eb = 255 and fb = 0) else '0';
  a_nan <= '1' when (ea = 255 and fa /= 0) else '0';
  b_nan <= '1' when (eb = 255 and fb /= 0) else '0'; -- masih belum paham
	
	--masih belum paham--
	-- prioritas: Nan > inf > zero > normal
	res_nan <= a_nan or b_nan or (a_zero and b_inf) or (a_inf and b_zero);
	res_inf <= (a_inf or b_inf) and not res_nan;
	res_zero <= (a_zero or b_zero) and not res_nan;
	
	-- =============================================
	-- 3. XOR : sign hasil
	-- =============================================
	s <= sa xor sb;
	
	-- =============================================
	-- 4. EXPONENT ADDER : E = Ea + Eb + 769
	-- =============================================
	e_sum <= resize(ea_eff, 11) + resize(eb_eff, 11) + to_unsigned(769, 11);
	
	-- =============================================
	-- 5. MULTIPLIER: 24 bit x 24 bit = 48 bit
	-- =============================================
	prod  <= ma*mb;
	
	-- =============================================
	-- 6. LEADING ONE DETECTOR
	-- =============================================
	-- masih ga ngertii --
	lod_proc: process(prod)
		variable pos: integer range 0 to 47;
	begin
		pos:=0;
		for i in 0 to 47 loop
			if prod(i) = '1' then
				pos := i;
			end if;
		end loop;
		p <= pos;
	end process lod_proc;

	-- =============================================
	-- 7. SHIFTER
	-- =============================================
	shifted <= shift_left(prod, 47-p);
	m <= shifted(46 downto 0) & "00000";
	
	-- =============================================
	-- 8. EXPONENT ADJUST : E_out = E_sum + p - 46
	-- =============================================
	e_out <= e_sum + to_unsigned(p,11) - to_unsigned(46, 11);
	
	-- =============================================
	-- 9. PACK : S | E | M
	-- =============================================
	packed <= s & std_logic_vector(e_out) & std_logic_vector(m);
	
	-- =============================================
	-- 10. MUX HASIL AKHIR (4 ke 1)
	-- =============================================
	inf_val <= s & "11111111111" & (51 downto 0 => '0');
	zero_val <= s & (62 downto 0 => '0');
	
	result_o <= NAN_C when res_nan = '1' else
					inf_val when res_inf = '1' else
					zero_val when res_zero = '1' else
					packed;
					
	is_nan_o <= res_nan;
	is_inf_o <= res_inf;
	is_zero_o <=res_zero;


end architecture rtl;