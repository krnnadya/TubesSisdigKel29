library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity uart_tx is
	generic(
		CLKS_PER_BIT : integer := 434
	);
	port(
		clk: in std_logic;
		rst: in std_logic;
		tx_start_i: in std_logic;
		tx_data_i: in std_logic_vector(7 downto 0);
		tx_o: out std_logic;
		tx_busy_o: out std_logic;
		tx_done_o: out std_logic
	);
end entity uart_tx;

architecture rtl of uart_tx is
	type state_t is (S_IDLE, S_START, S_DATA, S_STOP);
	signal state : state_t := S_IDLE;
	
	signal clk_cnt : integer range 0 to CLKS_PER_BIT - 1 := 0;
	signal bit_idx: integer range 0 to 7 := 0;
	signal data_reg : std_logic_vector(7 downto 0) := (others => '0');
	signal tx_reg : std_logic := '1'; -- jalur UART diam = '1'
	signal busy_reg: std_logic := '0';
	signal done_reg: std_logic := '0'; -- tanda byte selesai
	
begin
	
	process (clk)
	begin
		if rising_edge(clk) then
			if rst = '1' then
				state <= S_IDLE;
				clk_cnt <= 0;
				bit_idx <= 0;
				tx_reg <= '1';
				busy_reg <= '0';
				done_reg <= '0';
			else
				done_reg <= '0'; -- default
				case state is
				
					-- menunggu perintah
					when S_IDLE =>
						tx_reg <= '1';
						clk_cnt <= 0;
						bit_idx <= 0;
						if tx_start_i = '1' then
							data_reg <= tx_data_i; -- simpan byte
							busy_reg <= '1';
							state <= S_START;
						else
							busy_reg <= '0';
						end if;
						
					-- kirim start bit (0) selama 1 bit
					when S_START =>
						tx_reg <= '0';
						if clk_cnt = CLKS_PER_BIT - 1 then
							clk_cnt <= 0;
							state <= S_DATA;
						else
							clk_cnt <= clk_cnt + 1;
						end if;
						
					-- kirim 8 bit, LSB dulu (least significant bit/paling kiri)
					when S_DATA =>
						tx_reg <= data_reg(bit_idx);
						if clk_cnt = CLKS_PER_BIT - 1 then
							clk_cnt <= 0;
							if bit_idx = 7 then
								bit_idx <= 0;
								state <= S_STOP;
							else
								bit_idx <= bit_idx + 1;
							end if;
						else
							clk_cnt <= clk_cnt + 1;
						end if;
						
					-- kirim stop bit (1) lalu selesai
					when S_STOP => 
						tx_reg <= '1';
						if clk_cnt = CLKS_PER_BIT - 1 then
							clk_cnt <= 0;
							busy_reg <= '0';
							done_reg <= '1'; -- byte selesai terkirim
							state <= S_IDLE;
						else
							clk_cnt <= clk_cnt + 1;
						end if;
						
				
				end case;
			end if;
		end if;
	end process;
	
	tx_o <= tx_reg;
	tx_busy_o <= busy_reg;
	tx_done_o <= done_reg;
	
end architecture rtl;
					
