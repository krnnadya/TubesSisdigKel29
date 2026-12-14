--=====================================================================
-- Top-Level - Full Precision Floating Point Multiplier
-- Top-Level : Menyambungkan semua modul
--  PC --serial--> uart_rx --byte--> datapath --A,B--> fp_mul (di dalam datapath)
--   PC <--serial-- uart_tx <--byte-- datapath
--=====================================================================
library ieee;
use ieee.std_logic_1164.all;

entity top_level is
	generic(
		CLKS_PER_BIT : integer := 434              -- 50 MHz / 115200 baud
	);
	port(
		clk       : in  std_logic;                 -- CLOCK_50
		rst       : in  std_logic;                 -- KEY[0], aktif '0' (ditekan = reset)
		uart_rx_i : in  std_logic;                 -- UART_RXD (dari PC)
		uart_tx_o : out std_logic;                 -- UART_TXD (ke PC)
		led_busy  : out std_logic;                 -- LEDG[0]
		led_done  : out std_logic;                 -- LEDG[1]
		led_nan   : out std_logic;                 -- LEDG[2]
		led_inf   : out std_logic;                 -- LEDG[3]
		led_zero  : out std_logic;                 -- LEDG[4]
		led_state : out std_logic_vector(3 downto 0)  -- LEDR[3..0], nomor state (debug)
	);
end entity top_level;

architecture structural of top_level is

	-- ---------- reset ----------
	-- KEY[0] aktif '0'. uart_rx, uart_tx, fsm memakai reset aktif '0',
	-- sedangkan datapath memakai reset aktif '1', jadi dibalik dulu.
	signal rst_dp : std_logic;

	-- ---------- data ----------
	signal rx_data : std_logic_vector(7 downto 0);   -- uart_rx  -> datapath
	signal tx_data : std_logic_vector(7 downto 0);   -- datapath -> uart_tx

	-- ---------- status: ke FSM ----------
	signal rx_valid : std_logic;                     -- dari uart_rx
	signal cnt_eq_8 : std_logic;                     -- dari datapath: 8 byte diterima / 8 byte terkirim
	signal tx_busy  : std_logic;                     -- dari uart_tx
	signal tx_done  : std_logic;                     -- dari uart_tx

	-- ---------- kontrol: dari FSM ----------
	signal load_shift, clr_cnt, load_ab, load_result : std_logic;
	signal load_tx, tx_start, tx_next, clr_led, set_done : std_logic;

begin

	rst_dp <= not rst;

	-- =================================================================
	-- 1. UART RX : serial -> 1 byte + pulsa rx_valid
	-- =================================================================
	U_RX : entity work.uart_rx
		generic map( CLKS_PER_BIT => CLKS_PER_BIT )
		port map(
			clk        => clk,
			rst_n      => rst,
			rx_i       => uart_rx_i,
			rx_data_o  => rx_data,
			rx_valid_o => rx_valid
		);

	-- =================================================================
	-- 2. DATAPATH : penampung 8 byte, Reg A/B, fp_mul, Reg hasil,
	--               antrean kirim, penghitung byte, register LED
	-- =================================================================
	U_DP : entity work.datapath
		port map(
			clk         => clk,
			rst         => rst_dp,
			rx_data_i   => rx_data,
			clr_cnt     => clr_cnt,
			load_shift  => load_shift,
			load_ab     => load_ab,
			load_result => load_result,
			load_tx     => load_tx,
			tx_next     => tx_next,
			clr_led     => clr_led,
			set_done    => set_done,
			cnt_eq_8_o  => cnt_eq_8,
			tx_data_o   => tx_data,
			led_busy_o  => led_busy,
			led_done_o  => led_done,
			led_nan_o   => led_nan,
			led_inf_o   => led_inf,
			led_zero_o  => led_zero
		);

	-- =================================================================
	-- 3. UART TX : 1 byte -> serial
	-- =================================================================
	U_TX : entity work.uart_tx
		generic map( CLKS_PER_BIT => CLKS_PER_BIT )
		port map(
			clk        => clk,
			rst_n      => rst,
			tx_start_i => tx_start,
			tx_data_i  => tx_data,
			tx_o       => uart_tx_o,
			tx_busy_o  => tx_busy,
			tx_done_o  => tx_done
		);

	-- =================================================================
	-- 4. FSM : control unit
	-- =================================================================
	U_FSM : entity work.fsm
		port map(
			clk         => clk,
			reset       => rst,
			-- status
			rx_valid    => rx_valid,
			byte_8      => cnt_eq_8,
			tx_busy     => tx_busy,
			tx_done     => tx_done,
			-- kontrol
			load_shift  => load_shift,
			clr_cnt_rx  => clr_cnt,
			load_AB     => load_ab,
			load_result => load_result,
			load_tx     => load_tx,
			tx_start    => tx_start,
			tx_next     => tx_next,
			clr_led     => clr_led,
			set_done    => set_done,
			busy        => open,          -- LED busy sudah diambil dari datapath
			-- debug
			state_dbg   => led_state
		);

end architecture structural;
