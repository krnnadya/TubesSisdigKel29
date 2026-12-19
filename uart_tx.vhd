-------------------------------------------------------------------------------
-- TUGAS BESAR SISTEM DIGITAL EL2002
-- KELOMPOK 29
--
-- Deskripsi Modul:
-- Modul uart_tx mengubah data 8 bit menjadi data serial ke PC
-- Format data: 1 start bit, 8 bit data (LSB dahulu), 1 stop bit, baud rate 115200
--
-- Input dan Output:
-- Parameter:
-- 1. CLKS_PER_BIT : lama 1 bit dalam siklus clock (50.000.000/115.200 = 434)
--
-- INPUT:
-- 1. Global: clk, rst (aktif saat '1')
-- 2. Jalur serial: tx_start_i (perintah mulai dikirim)
-- 3. Data: tx_data_i (byte yang akan dikirim)
--
-- OUTPUT:
-- 1. Jalur serial: tx_o (data ke PC, bernilai '1' saat diam)
-- 2. Status: tx_busy_o (sedang mengirim),
-- 			  tx_done_o ('1' selama 1 clock saat byte selesai dikirim)
-------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- ===========================================================
-- Entity: Daftar Input dan Output
-- ===========================================================
entity uart_tx is
	generic(
		CLKS_PER_BIT : integer := 434 -- lama 1 bit dalam clock
	);
	port(
		clk: in std_logic; -- clock 50 MHz
		rst: in std_logic; -- reset active high
		tx_start_i: in std_logic; -- perintah mulai dikirim
		tx_data_i: in std_logic_vector(7 downto 0); -- byte yang akan dikirim
		tx_o: out std_logic; -- data serial ke PC
		tx_busy_o: out std_logic; -- sedang mengirim
		tx_done_o: out std_logic -- byte selesai dikirim
	);
end entity uart_tx;

-- ===========================================================
-- Arsitektur: Proses mengirim data serial
-- ===========================================================
architecture rtl of uart_tx is
	
	-- Empat tahap pengiriman 1 byte:
	-- S_IDLE: menunggu perintah kirim
	-- S_START: mengirim start bit
	-- S_DATA: mengirim 8 bit data
	-- S_STOP: mengirim stop bit
	type state_t is (S_IDLE, S_START, S_DATA, S_STOP);
	signal state : state_t := S_IDLE; -- tahap yang sedang berjalan
	
	signal clk_cnt : integer range 0 to CLKS_PER_BIT - 1 := 0; -- penghitung lama 1 bit
	signal bit_idx: integer range 0 to 7 := 0; -- nomor bit yang sedang dikirim
	signal data_reg : std_logic_vector(7 downto 0) := (others => '0'); -- byte yang sedang dikirim
	signal tx_reg : std_logic := '1'; -- jalur UART diam = '1'
	signal busy_reg: std_logic := '0'; -- tanda sedang mengirim
	signal done_reg: std_logic := '0'; -- tanda byte selesai
	
begin
	
	-- ===========================================================
	-- Proses pengiriman 1 byte
	-- terjadi saat rising edge clock
	-- ===========================================================
	process (clk)
	begin
		if rising_edge(clk) then
		
			-- reset akan kembali ke kondisi awal, jalur serial diam
			if rst = '1' then
				state <= S_IDLE;
				clk_cnt <= 0;
				bit_idx <= 0;
				tx_reg <= '1';
				busy_reg <= '0';
				done_reg <= '0';
			else
				-- nilai awal '0', sehingga done hanya aktif selama 1 clock
				done_reg <= '0';
				
				case state is
				
					-- S_IDLE: jalur ('1'), menunggu perintah dari FSM
					when S_IDLE =>
						tx_reg <= '1'; -- dibuat diam
						clk_cnt <= 0;
						bit_idx <= 0;
						if tx_start_i = '1' then
							data_reg <= tx_data_i; -- simpan byte
							busy_reg <= '1'; -- tanda sedang mengirim
							state <= S_START;
						else
							busy_reg <= '0'; -- belum ada perintah
						end if;
						
					-- S_START: kirim start bit (0) selama 1 bit/434 clock
					when S_START =>
						tx_reg <= '0'; -- start bit
						if clk_cnt = CLKS_PER_BIT - 1 then
							clk_cnt <= 0;
							state <= S_DATA; -- start bit selesai
						else
							clk_cnt <= clk_cnt + 1; -- belum 1 bit
						end if;
						
					-- S_DATA: kirim 8 bit, LSB dulu (least significant bit/paling kanan)
					when S_DATA =>
						tx_reg <= data_reg(bit_idx); -- keluarkan bit ke jalur serial
						if clk_cnt = CLKS_PER_BIT - 1 then
							clk_cnt <= 0;
							if bit_idx = 7 then
								bit_idx <= 0;
								state <= S_STOP; -- 8 bit sudah terkirim
							else
								bit_idx <= bit_idx + 1; -- lanjut ke bit berikutnya
							end if;
						else
							clk_cnt <= clk_cnt + 1; -- jika belum 1 bit
						end if; 
						
					-- S_STOP: kirim stop bit (1) selama 434 clock lalu selesai
					when S_STOP => 
						tx_reg <= '1';
						if clk_cnt = CLKS_PER_BIT - 1 then
							clk_cnt <= 0;
							busy_reg <= '0'; -- tidak sedang mengirim lagi
							done_reg <= '1'; -- byte selesai terkirim
							state <= S_IDLE; -- kembali ke State IDLE dan siap mengirim byte selanjutnya
						else
							clk_cnt <= clk_cnt + 1; -- belum 1 bit
						end if;
						
				
				end case;
			end if;
		end if;
	end process;
	-- ===========================================================
	-- Keluaran
	-- ===========================================================
	tx_o <= tx_reg; -- data serial ke PC
	tx_busy_o <= busy_reg; -- status sedang mengirim ke FSM
	tx_done_o <= done_reg; -- tanda byte selesai dikirim ke FSM
	
end architecture rtl;
					
