library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity datapath is
	port(
		clk : in std_logic;
		rst : in std_logic;
		
		rx_data_i : in std_logic_vector(7 downto 0);
		
		clr_cnt: in std_logic; -- nolkan perhitungan byte
		load_shift: in std_logic; -- simpan byte baru ke penampung
		load_ab: in std_logic; -- simpan A dan B
		load_result: in std_logic; -- simpan hasil perkalian + flag
		load_tx: in std_logic; -- masukkan hasil ke antrean
		tx_next: in std_logic; -- geser antrean ke byte selanjutnya
		clr_led: in std_logic; -- matikan LED hasil lama, nyalakan busy
		set_done: in std_logic; -- nyalakan LED done, matikan busy
		
		cnt_eq_8_o : out std_logic;
		
		tx_data_o: out std_logic_vector( 7 downto 0);
		
		led_busy_o: out std_logic;
		led_done_o:  out std_logic;
		led_nan_o:  out std_logic;
		led_inf_o:  out std_logic;
		led_zero_o:  out std_logic
		
	);
end entity datapath;

architecture rtl of datapath is

	signal shift_q: std_logic_vector(63 downto 0) := (others=> '0'); -- penampung 8 byte
	signal byte_cnt: unsigned(3 downto 0):= (others => '0');
	signal reg_a: std_logic_vector(31 downto 0):= (others =>'0');
	signal reg_b: std_logic_vector(31 downto 0):=(others => '0');
	
	signal mul_result: std_logic_vector(63 downto 0);
	signal mul_nan, mul_inf, mul_zero: std_logic;
	
	signal result_reg: std_logic_vector(63 downto 0):=(others => '0');
	signal tx_shift: std_logic_vector(63 downto 0):=(others => '0');
	
	signal busy_r, done_r, nan_r, inf_r, zero_r: std_logic := '0';
	
begin

	--==============================================
	-- inti perkalian (kombinasional)
	--==============================================
	u_mul : entity work.fp_mul
		port map(
			a_i => reg_a,
			b_i => reg_b,
			result_o => mul_result,
			is_nan_o => mul_nan,
			is_inf_o => mul_inf,
			is_zero_o => mul_zero
		);
	--==============================================
	-- semua register
	--==============================================
	process (clk)
	begin
		if rising_edge(clk) then
			if rst = '1' then
				shift_q <= (others => '0');
				byte_cnt <= (others => '0');
				reg_a <= (others => '0');
				reg_b <= (others => '0');
				result_reg <= (others => '0');
				tx_shift <= (others => '0');
				busy_r <= '0';
				done_r <= '0';
				nan_r <= '0';
				inf_r <= '0';
				zero_r <= '0';
			else
			 
				-- 1. Penampung 8 byte: byte baru masuk dari kanan
				-- byte lama geser ke kiri
				if load_shift = '1' then
					shift_q <= shift_q(55 downto 0) & rx_data_i;
				end if;
				
				-- 2. Penghitung byte (saat menerima dan mengirim)
				if clr_cnt = '1' then
					byte_cnt <= (others => '0');
				elsif load_shift = '1' or tx_next = '1' then
					byte_cnt <= byte_cnt + 1;
				end if;
				
				-- 3. Reg A, B: 4 byte pertama = A, 4 byte terakhir = B
				if load_ab = '1' then
					reg_a <= shift_q(63 downto 32);
					reg_b <= shift_q(31 downto 0);
				end if;
				
				-- 4. Register hasil + flag hasil
				if load_result = '1' then
					result_reg <= mul_result;
					nan_r <= mul_nan;
					inf_r <= mul_inf;
					zero_r <= mul_zero;
				end if;
				
				-- 5. Antrean kirim: byte paling atas dikirim duluan
				if load_tx = '1' then
					tx_shift <= result_reg;
				elsif tx_next = '1' then
					tx_shift <= tx_shift(55 downto 0) & x"00";
				end if;
				
				-- 6. Register LED
				if clr_led = '1' then
					busy_r <= '1';
					done_r <= '0';
					nan_r <= '0';
					inf_r <= '0';
					zero_r <= '0';
				end if;
				if set_done = '1' then
					busy_r <= '0';
					done_r <= '1';
				end if;
				
			end if;
		end if;
	end process;
	
	-- =============================
	-- keluaran
	-- =============================
	cnt_eq_8_o <= '1' when byte_cnt = 8 else '0';
	tx_data_o <= tx_shift(63 downto 56);
	
	led_busy_o <= busy_r;
	led_done_o <= done_r;
	led_nan_o <= nan_r;
	led_inf_o <= inf_r;
	led_zero_o <= zero_r;
	
end architecture rtl;