library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity uart_rx is
	generic(
		CLKS_PER_BIT: integer := 434 -- frek clock/baud rate (50 000 000 /115 200) = 434
	);
	port(
		clk : in std_logic; --clock 50 MHz
		rst : in std_logic; -- reset aktif tinggi
		rx_i : in std_logic; -- jalur serial PC
		rx_data_o : out std_logic_vector(7 downto 0); -- byte yang diterima
		rx_valid_o : out std_logic --pulsa 1 clock: byte baru siap
	);
end entity uart_rx;

architecture rtl of uart_rx is
	
	type state_t is (S_IDLE, S_START, S_DATA, S_STOP);
	signal state: state_t := S_IDLE;
	
	signal rx_sync1 : std_logic := '1'; -- synchronizer 1
	signal rx_sync2 : std_logic := '1'; -- synchronizer 2
	signal clk_cnt : integer range 0 to CLKS_PER_BIT - 1 := 0; -- penghitung lama 1 bit
	signal bit_idx : integer range 0 to 7 := 0;
	signal data_reg : std_logic_vector(7 downto 0):= (others => '0');
	signal valid_reg: std_logic := '0';
	
begin

	process(clk)
	begin
		if rising_edge(clk) then
		
			rx_sync1 <= rx_i;
			rx_sync2 <= rx_sync1;
			
			if rst = '1' then
				state <= S_IDLE;
				clk_cnt <= 0;
				bit_idx <= 0;
				valid_reg <= '0';
				
			else
				valid_reg <= '0';
				
				case state is
				
					-- menunggu start bit
					when S_IDLE =>
						clk_cnt <= 0;
						bit_idx <= 0;
						if rx_sync2 = '0' then
							state <= S_START;
						end if;
						
					-- tunggu setengah bit
					when S_START =>
						if clk_cnt = (CLKS_PER_BIT - 1)/2 then
							clk_cnt <= 0;
							if rx_sync2 = '0' then
								state <= S_DATA; -- start bit valid
							else
								state <= S_IDLE;
								
							end if;
						else
							clk_cnt <= clk_cnt + 1;
						end if;
						
					-- ambil 8 bit
					when S_DATA =>
						if clk_cnt = CLKS_PER_BIT - 1 then
							clk_cnt <= 0;
							data_reg(bit_idx) <= rx_sync2;
							if bit_idx = 7 then
								bit_idx <= 0;
								state <= S_STOP;
							else
								bit_idx <= bit_idx + 1;
							end if;
						else
							clk_cnt <= clk_cnt + 1; 
						end if;
						
					-- tunggu stop bit, dan byte sudah lengkap
					when S_STOP =>
						if clk_cnt = CLKS_PER_BIT - 1 then
							clk_cnt <= 0;
							valid_reg <= '1';
							state <= S_IDLE;
						else 
							clk_cnt <= clk_cnt + 1;
						end if;
						
				end case;
			end if;
		end if;
	end process;
	
	rx_data_o <= data_reg;
	rx_valid_o <= valid_reg;

end architecture rtl;