-------------------------------------------------------------------------------
-- TUGAS BESAR SISTEM DIGITAL EL2002
-- KELOMPOK 29
--
-- Deskripsi Modul:
-- Modul uart_rx mengubah data serial dari PC menjadi data 8 bit.
-- Format data: 1 start bit, 8 bit data (LSB dulu), 1 stop bid, baud rate 115200
--
-- Input dan Output:
-- Parameter:
-- 1. CLKS_PER_BIT : lama 1 bit dalam siklus clock (50.000.000/115.200 = 434)
--
-- INPUT:
-- 1. Global: clk, rst (aktif saat '1')
-- 2. Jalur serial: rx_i (data dari pc)
--
-- OUTPUT:
-- 1. Data: rx_data_o (byte yang diterima)
-- 2. Status: rx_valid_o ('1' selama 1 clock saat byte sudah siap)
-------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- ===========================================================
-- Entity: Daftar Input dan Output
-- ===========================================================
entity uart_rx is
	generic(
		CLKS_PER_BIT: integer := 434 -- frek clock/baud rate (50 000 000 /115 200) = 434
	);
	port(
		clk : in std_logic; -- clock 50 MHz
		rst : in std_logic; -- reset active high
		rx_i : in std_logic; -- jalur serial PC
		rx_data_o : out std_logic_vector(7 downto 0); -- byte yang diterima
		rx_valid_o : out std_logic -- pulsa 1 clock: byte baru siap
	);
end entity uart_rx;

-- ===========================================================
-- Arsitektur: Proses menerima data
-- ===========================================================
architecture rtl of uart_rx is
	
	-- Empat tahap penerimaan 1 byte
	-- S_IDLE : menunggu start bit
	-- S_START : memastikan start bit benar
	-- S_DATA : membaca 8 bit data
	-- S_STOP : melewati stop bit
	type state_t is (S_IDLE, S_START, S_DATA, S_STOP);
	signal state: state_t := S_IDLE; -- tahap yang sedang berjalan
	
	-- untuk menstabilkan sinyal dari PC
	signal rx_sync1 : std_logic := '1'; -- synchronizer 1
	signal rx_sync2 : std_logic := '1'; -- synchronizer 2
	
	
	signal clk_cnt : integer range 0 to CLKS_PER_BIT - 1 := 0; -- penghitung lama 1 bit
	signal bit_idx : integer range 0 to 7 := 0; -- nomor bit yang sedang dibaca
	signal data_reg : std_logic_vector(7 downto 0):= (others => '0'); -- penampung 1 byte
	signal valid_reg: std_logic := '0'; -- tanda byte sudah siap
	
begin

	-- ===========================================================
	-- Proses penerimaan 1 byte
	-- saat rising edge clock
	-- ===========================================================
	process(clk)
	begin
		if rising_edge(clk) then
		
			-- sinyal dari PC tidak selaras dengan clock FPGA sehingga dilewatkan
			-- dua register dulu
			rx_sync1 <= rx_i;
			rx_sync2 <= rx_sync1;
			
			-- kembali ke kondisi awal
			if rst = '1' then
				state <= S_IDLE;
				clk_cnt <= 0;
				bit_idx <= 0;
				valid_reg <= '0';
				
			else
				-- Nilai awal '0' sehingga valid hanya aktif selama 1 clock
				valid_reg <= '0';
				
				case state is
				
					-- S_IDLE: menunggu start bit
					when S_IDLE =>
						clk_cnt <= 0;
						bit_idx <= 0;
						if rx_sync2 = '0' then -- akan ke start ketika rx_sync2 = 0
							state <= S_START;
						end if;
						
					-- S_START: tunggu setengah bit
					-- memastikan PC ingin mengirim data
					when S_START =>
						if clk_cnt = (CLKS_PER_BIT - 1)/2 then
							clk_cnt <= 0;
							if rx_sync2 = '0' then -- jika masih berlanjut
								state <= S_DATA; -- masih '0', start bit valid
							else
								state <= S_IDLE; -- sudah '1', sehingga tidak lanjut
													  -- ke proses S_DATA
								
							end if;
						else
							clk_cnt <= clk_cnt + 1;
						end if;
						
					-- S_DATA: baca 8 bit data, mulai dari LSB
					when S_DATA =>
						if clk_cnt = CLKS_PER_BIT - 1 then -- jika sudah 434 clock
							clk_cnt <= 0; -- jika sudah, reset hitungan
							data_reg(bit_idx) <= rx_sync2; -- simpan nilai kabel
							if bit_idx = 7 then -- mengecek apakah sudah bit terakhir
								bit_idx <= 0; -- jika iya balik ke 0
								state <= S_STOP;
							else
								bit_idx <= bit_idx + 1; -- jika belum, bit_idx + 1
							end if;
						else
							clk_cnt <= clk_cnt + 1; 
						end if;
						
					-- tunggu stop bit, dan byte sudah lengkap
					when S_STOP =>
						if clk_cnt = CLKS_PER_BIT - 1 then -- jika sudah 434 clock
							clk_cnt <= 0;
							valid_reg <= '1'; -- byte siap diambil
							state <= S_IDLE; -- balik menunggu byte berikutnya
						else 
							clk_cnt <= clk_cnt + 1;
						end if;
						
				end case;
			end if;
		end if;
	end process;
	
	rx_data_o <= data_reg; -- akan dikirim ke datapath
	rx_valid_o <= valid_reg; -- akan dikirim ke fsm

end architecture rtl;
