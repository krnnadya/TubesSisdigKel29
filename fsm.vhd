-------------------------------------------------------------------------------
-- TUGAS BESAR SISTEM DIGITAL EL2002
-- KELOMPOK 29
--
-- Deskripsi Modul:
-- Mengatur urutan kerja sistem, mulai dari menerima input, menyimpan
-- dan menghitung hasil perkalian, hingga mengirimkan hasilnya ke PC.
--
-- Input dan Output:
-- INPUT:
-- 1. Sinyal : clk, reset
-- 2. Sinyal status : rx_valid, byte_8, tx_busy, tx_done
--
-- OUTPUT:
-- 1. Sinyal kontrol : load_shift, clr_cnt, load_AB, load_result, load_tx, tx_start
--	   tx_next, clr_led, set_done, busy
-- 2. Debug : state_dbg
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;

entity fsm is
	port(
		clk         : in  std_logic;	-- clock 50 MHz
		reset       : in  std_logic;  -- button KEY[0], active LOW

		-- ===== STATUS =====
		rx_valid    : in  std_logic;  -- dari uart_rx
		byte_8    	: in  std_logic;  -- dari datapath
		tx_busy     : in  std_logic;  -- dari uart_tx
		tx_done     : in  std_logic;  -- dari uart_tx

		-- ===== KONTROL =====
		load_shift  : out std_logic;  -- ke datapath : simpan byte baru, byte_cnt+1
		clr_cnt	   : out std_logic;  -- ke datapath : byte_cnt <= 0
		load_AB     : out std_logic;  -- ke Reg A, Reg B
		load_result : out std_logic;  -- ke Reg hasil + Reg flag
		load_tx     : out std_logic;  -- ke datapath : salin hasil
		tx_start    : out std_logic;  -- ke uart_tx   : kirim tx_data
		tx_next     : out std_logic;  -- ke datapath : geser 8 bit, byte_cnt+1
		clr_led     : out std_logic;  -- ke Reg LED   : matikan done/NaN/Inf/Zero, nyalakan busy
		set_done    : out std_logic;  -- ke Reg LED   : nyalakan done, matikan busy
		busy        : out std_logic;  -- langsung ke LED busy

		-- ===== DEBUG: nomor state =====
		state_dbg   : out std_logic_vector(3 downto 0) -- menampilkan current state
	);
end entity fsm;

architecture rtl of fsm is

	type state_t is (IDLE, RX, LATCH, COUNT,
	                 TX_LOAD, TX_SEND, TX_WAIT, TX_SHIFT, DONE);
	signal state, next_state : state_t;
	
begin
	-- ============================================================
	-- PROSES 1 : REGISTER STATE
	-- ============================================================
	state_reg : process(clk, reset)
	begin
		if reset = '0' then
			state <= IDLE;
		elsif rising_edge(clk) then
			state <= next_state;
		end if;
	end process state_reg;

	-- ============================================================
	-- PROSES 2 : NEXT-STATE LOGIC + OUTPUT LOGIC
	-- ============================================================
	comb : process(state, rx_valid, byte_8, tx_busy, tx_done)
	begin
		-- nilai default
		next_state  <= state;
		load_shift  <= '0';
		clr_cnt     <= '0';
		load_AB     <= '0';
		load_result <= '0';
		load_tx     <= '0';
		tx_start    <= '0';
		tx_next     <= '0';
		clr_led     <= '0';
		set_done    <= '0';
		busy        <= '1';

		-- isi per state
		case state is

			-- Menunggu byte pertama dari PC.
			when IDLE =>
				busy <= '0';
				if rx_valid = '1' then
					load_shift <= '1';
					clr_led    <= '1';
					next_state <= RX;
				end if;

			-- Menerima byte sampai 8.
			when RX =>
				load_shift <= rx_valid;
				if byte_8 = '1' then
					next_state <= LATCH;
				end if;

			-- Mengunci 32 bit A & 32 bit B -> salin ke Reg A dan Reg B.
			when LATCH =>
				load_AB    <= '1';
				clr_cnt    <= '1';
				next_state <= COUNT;

			-- Menghitung A kali B
			when COUNT =>
				load_result <= '1';
				next_state  <= TX_LOAD;

			-- Menyalin hasil 64 bit ke tx_buffer.
			when TX_LOAD =>
				load_tx    <= '1';
				next_state <= TX_SEND;

			-- Menyuruh uart_tx mengirim 1 byte (DONE jika sudah 8 byte).
			when TX_SEND =>
				if byte_8 = '1' then
					next_state <= DONE;
				elsif tx_busy = '0' then
						tx_start   <= '1';
						next_state <= TX_WAIT;
				end if;

			-- Menunggu 1 byte selesai terkirim.
			when TX_WAIT =>
				if tx_done = '1' then
					next_state <= TX_SHIFT;
				end if;

			-- Menyiapkan byte berikutnya.
			when TX_SHIFT =>
				tx_next <= '1';
				next_state <= TX_SEND;

			-- Meyalakan LED done (kembali ke IDLE).
			when DONE =>
				set_done   <= '1';
				clr_cnt    <= '1';
				next_state <= IDLE;

		end case;
	end process comb;

	-- ============================================================
	-- DEBUG : nomor state (0..8)
	-- ============================================================
	with state select state_dbg <=
		"0000" when IDLE,
		"0001" when RX,
		"0010" when LATCH,
		"0011" when COUNT,
		"0100" when TX_LOAD,
		"0101" when TX_SEND,
		"0110" when TX_WAIT,
		"0111" when TX_SHIFT,
		"1000" when DONE;

end architecture rtl;
