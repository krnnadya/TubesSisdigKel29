--=====================================================================
-- Control Unit (FSM) - Full Precision Floating Point Multiplier
-- Tugas FSM: mengatur urutan
--   terima 8 byte (UART RX) -> kunci A,B -> hitung -> simpan hasil
--   -> kirim 8 byte (UART TX) -> selesai -> kembali ke IDLE
--=====================================================================
library ieee;
use ieee.std_logic_1164.all;

entity fsm is
	port(
		clk         : in  std_logic;	-- clock 50 MHz
		reset       : in  std_logic;  -- button KEY[0], active LOW

		-- ===== STATUS =====
		rx_valid    : in  std_logic;  -- dari uart_rx
		byte_8    	: in  std_logic;  -- dari rx_buffer
		tx_last     : in  std_logic;  -- dari tx_buffer
		tx_busy     : in  std_logic;  -- dari uart_tx
		tx_done     : in  std_logic;  -- dari uart_tx

		-- ===== KONTROL =====
		load_shift  : out std_logic;  -- ke rx_buffer : simpan byte baru, cnt_rx+1
		clr_cnt_rx  : out std_logic;  -- ke rx_buffer : cnt_rx <= 0
		load_AB     : out std_logic;  -- ke Reg A, Reg B
		load_result : out std_logic;  -- ke Reg hasil + Reg flag
		load_tx     : out std_logic;  -- ke tx_buffer : salin hasil, cnt_tx <= 0
		tx_start    : out std_logic;  -- ke uart_tx   : kirim tx_data
		tx_next     : out std_logic;  -- ke tx_buffer : geser 8 bit, cnt_tx+1
		clr_led     : out std_logic;  -- ke Reg LED   : matikan done/NaN/Inf/Zero
		set_done    : out std_logic;  -- ke Reg LED   : nyalakan done
		busy        : out std_logic;  -- langsung ke LED busy

		-- ===== DEBUG: nomor state (boleh ke HEX0 / LEDR, boleh dibiarkan) =====
		state_dbg   : out std_logic_vector(3 downto 0) -- gapaham debug
	);
end entity fsm;

architecture rtl of fsm is

	type state_t is (IDLE, RX, LATCH, COUNT,
	                 TX_LOAD, TX_SEND, TX_WAIT, TX_SHIFT, DONE);
	signal state, next_state : state_t;

begin

	-- =================================================================
	-- PROSES 1 : REGISTER STATE
	-- =================================================================
	state_reg : process(clk, reset)
	begin
		if reset = '0' then
			state <= IDLE;
		elsif rising_edge(clk) then
			state <= next_state;
		end if;
	end process state_reg;

	-- =================================================================
	-- PROSES 2 : NEXT-STATE LOGIC + OUTPUT LOGIC (kombinasional)
	-- =================================================================
	comb : process(state, rx_valid, byte_8, tx_busy, tx_done, tx_last)
	begin
		-- (a) nilai default
		next_state  <= state;
		load_shift  <= '0';
		clr_cnt_rx  <= '0';
		load_AB     <= '0';
		load_result <= '0';
		load_tx     <= '0';
		tx_start    <= '0';
		tx_next     <= '0';
		clr_led     <= '0';
		set_done    <= '0';
		busy        <= '1';

		-- (b) isi per state
		case state is

			-- Menunggu byte pertama dari PC.
			when IDLE =>
				busy <= '0';
				if rx_valid = '1' then
					load_shift <= '1';   -- byte pertama langsung disimpan
					clr_led    <= '1';   -- LED hasil lama baru dimatikan sekarang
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
				clr_cnt_rx <= '1';
				next_state <= COUNT;

			-- Menghitung A kali B
			when COUNT =>
				load_result <= '1';
				next_state  <= TX_LOAD;

			-- Menyalin hasil 64 bit ke tx_buffer.
			when TX_LOAD =>
				load_tx    <= '1';
				next_state <= TX_SEND;

			-- Menyuruh uart_tx mengirim 1 byte (jika kosong).
			when TX_SEND =>
				if tx_busy = '0' then
					tx_start   <= '1';
					next_state <= TX_WAIT;
				end if;

			-- Menunggu 1 byte selesai terkirim.
			when TX_WAIT =>
				if tx_done = '1' then
					next_state <= TX_SHIFT;
				end if;

			-- Menyiapkan byte berikutnya (DONE jika sudah 8 byte).
			when TX_SHIFT =>
				tx_next <= '1';
				if tx_last = '1' then
					next_state <= DONE;
				else
					next_state <= TX_SEND;
				end if;

			-- Meyalakan LED done (kembali ke IDLE).
			when DONE =>
				set_done   <= '1';
				next_state <= IDLE;

		end case;
	end process comb;

	-- =================================================================
	-- DEBUG : nomor state (0..8), berguna di testbench dan di board
	-- =================================================================
	with state select state_dbg <=	-- pakai LEDR[3..0]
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
