library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity PingPong_Sequential is
    Port (
        i_clk      : in  STD_LOGIC;
        i_rst      : in  STD_LOGIC;
        i_btn_pls  : in  STD_LOGIC;
        is_left  : in  STD_LOGIC;  -- ★ 新增：接板子上的指撥開關 (1=左板, 0=右板)
        comm_pin : inout STD_LOGIC;
        led      : out STD_LOGIC_VECTOR(7 downto 0)
    );
end PingPong_Sequential;

architecture Behavioral of PingPong_Sequential is

    type state_type is (IDLE, BALL_OUT, WAIT_AWAY, BALL_IN, POINT_WIN_WAIT, POINT_LOSE_WAIT, GAME_OVER);
    signal current_state : state_type := IDLE;

    signal my_score      : integer range 0 to 9 := 0;
    signal ball_pos      : STD_LOGIC_VECTOR(7 downto 0) := "00000000"; -- 改由狀態機初始化

    constant SPEED_MAX   : integer := 25_000_000;
    signal speed_cnt     : integer range 0 to SPEED_MAX := 0;
    signal move_tick     : STD_LOGIC := '0';

    ----------------------------------------------------------------
    -- 除頻器與按鍵去彈跳 (不變)
    ----------------------------------------------------------------
    constant bits : integer := 20;
    signal cnt    : unsigned(bits - 1 downto 0) := (others => '0');
    signal f_clk  : STD_LOGIC;

    signal btnM_reg      : STD_LOGIC := '0';
    signal btnM_pulse    : STD_LOGIC;
    signal btn_sync0, btn_sync1, btn_sync_prev : STD_LOGIC := '0';
    signal btn_evt       : STD_LOGIC := '0';

    ----------------------------------------------------------------
    -- 單線長短脈衝通訊 (TX/RX) (不變)
    ----------------------------------------------------------------
    constant PULSE_SHORT : integer := 50_000;   -- 1ms
    constant PULSE_LONG  : integer := 500_000;  -- 10ms 

    signal tx_start      : STD_LOGIC := '0';
    signal tx_is_long    : STD_LOGIC := '0';
    signal tx_cnt        : integer := 0;
    signal tx_active     : STD_LOGIC := '0';
    signal comm_out      : STD_LOGIC := '0';

    signal comm_in_sync0 : STD_LOGIC := '1';
    signal comm_in_sync1 : STD_LOGIC := '1';
    signal rx_cnt        : integer := 0;
    signal rx_pulse_pass : STD_LOGIC := '0';
    signal rx_pulse_lose : STD_LOGIC := '0';

begin

    comm_pin <= '0' when comm_out = '1' else 'Z';

    -- [除頻與按鍵去彈跳邏輯 - 與上次完全相同，此處簡化省略註解]
    frequencydivider: process(i_clk, i_rst)
    begin
        if i_rst = '1' then cnt <= (others => '0');
        elsif rising_edge(i_clk) then cnt <= cnt + 1;
        end if;
    end process;
    f_clk <= cnt(bits - 1);

    p_btn: process(f_clk, i_rst)
    begin
        if i_rst = '1' then btnM_reg <= '0';
        elsif rising_edge(f_clk) then btnM_reg <= i_btn_pls;
        end if;
    end process;
    btnM_pulse <= '1' when (i_btn_pls = '1' and btnM_reg = '0') else '0';

    process(i_clk, i_rst)
    begin
        if i_rst = '1' then
            btn_sync0 <= '0'; btn_sync1 <= '0'; btn_sync_prev <= '0'; btn_evt <= '0';
        elsif rising_edge(i_clk) then
            btn_sync0 <= btnM_pulse; btn_sync1 <= btn_sync0; btn_sync_prev <= btn_sync1;
            if btn_sync1 = '1' and btn_sync_prev = '0' then btn_evt <= '1';
            else btn_evt <= '0';
            end if;
        end if;
    end process;

    -- [TX/RX 通訊邏輯 - 與上次完全相同]
    process(i_clk, i_rst)
    begin
        if i_rst = '1' then
            tx_cnt <= 0; tx_active <= '0'; comm_out <= '0';
        elsif rising_edge(i_clk) then
            if tx_start = '1' and tx_active = '0' then
                tx_active <= '1';
                if tx_is_long = '1' then tx_cnt <= PULSE_LONG; else tx_cnt <= PULSE_SHORT; end if;
            end if;
            if tx_active = '1' then
                comm_out <= '1'; 
                if tx_cnt > 0 then tx_cnt <= tx_cnt - 1;
                else tx_active <= '0'; comm_out <= '0'; end if;
            else
                comm_out <= '0';
            end if;
        end if;
    end process;

    process(i_clk, i_rst)
    begin
        if i_rst = '1' then
            comm_in_sync0 <= '1'; comm_in_sync1 <= '1'; rx_cnt <= 0; rx_pulse_pass <= '0'; rx_pulse_lose <= '0';
        elsif rising_edge(i_clk) then
            if tx_active = '0' then comm_in_sync0 <= comm_pin; else comm_in_sync0 <= '1'; end if;
            comm_in_sync1 <= comm_in_sync0;
            rx_pulse_pass <= '0'; rx_pulse_lose <= '0';

            if comm_in_sync1 = '0' then
                if rx_cnt < PULSE_LONG + 100_000 then rx_cnt <= rx_cnt + 1; end if;
            else
                if rx_cnt > 0 then
                    if rx_cnt >= (PULSE_LONG - 100_000) then rx_pulse_lose <= '1'; 
                    elsif rx_cnt >= (PULSE_SHORT - 10_000) then rx_pulse_pass <= '1'; end if;
                    rx_cnt <= 0;
                end if;
            end if;
        end if;
    end process;

    ----------------------------------------------------------------
    -- 主狀態機 (★ 這裡加入了左右板的判斷邏輯)
    ----------------------------------------------------------------
    process(i_clk, i_rst)
    begin
        if i_rst = '1' then
            current_state <= IDLE;
            my_score <= 0;
            ball_pos <= "00000000";
            tx_start <= '0'; tx_is_long <= '0';
            led <= "00000000";
            speed_cnt <= 0; move_tick <= '0';
            
        elsif rising_edge(i_clk) then
            tx_start <= '0'; 

            if speed_cnt < SPEED_MAX then
                speed_cnt <= speed_cnt + 1; move_tick <= '0';
            else
                speed_cnt <= 0; move_tick <= '1';
            end if;

            case current_state is

                when IDLE =>
                    if btn_evt = '1' then
                        -- 左板發球在最左邊(bit 7)，右板發球在最右邊(bit 0)
                        if is_left = '1' then ball_pos <= "10000000"; else ball_pos <= "00000001"; end if;
                        current_state <= BALL_OUT; 
                    elsif rx_pulse_pass = '1' then
                        -- 接對方的發球：左板從最右邊(bit 0)接，右板從最左邊(bit 7)接
                        if is_left = '1' then ball_pos <= "00000001"; else ball_pos <= "10000000"; end if;
                        current_state <= BALL_IN; 
                    elsif rx_pulse_lose = '1' then
                        my_score <= my_score + 1;
                        current_state <= POINT_WIN_WAIT;
                    end if;

                when BALL_OUT =>
                    if move_tick = '1' then
                        if is_left = '1' then
                            -- 左板：球向右移 (Shift Right)
                            if ball_pos(0) = '1' then
                                tx_start <= '1'; tx_is_long <= '0'; current_state <= WAIT_AWAY;
                            else
                                ball_pos <= '0' & ball_pos(7 downto 1);
                            end if;
                        else
                            -- 右板：球向左移 (Shift Left)
                            if ball_pos(7) = '1' then
                                tx_start <= '1'; tx_is_long <= '0'; current_state <= WAIT_AWAY;
                            else
                                ball_pos <= ball_pos(6 downto 0) & '0';
                            end if;
                        end if;
                    end if;

                when BALL_IN =>
                    if is_left = '1' then
                        -- 左板接收中：球向左移，打擊判定在 bit 7
                        if btn_evt = '1' and ball_pos(7) = '1' then
                            current_state <= BALL_OUT; speed_cnt <= 0;
                        elsif btn_evt = '1' and ball_pos(7) = '0' then
                            tx_start <= '1'; tx_is_long <= '1'; current_state <= POINT_LOSE_WAIT;
                        elsif move_tick = '1' then
                            if ball_pos(7) = '1' then
                                tx_start <= '1'; tx_is_long <= '1'; current_state <= POINT_LOSE_WAIT;
                            else
                                ball_pos <= ball_pos(6 downto 0) & '0';
                            end if;
                        end if;
                    else
                        -- 右板接收中：球向右移，打擊判定在 bit 0
                        if btn_evt = '1' and ball_pos(0) = '1' then
                            current_state <= BALL_OUT; speed_cnt <= 0;
                        elsif btn_evt = '1' and ball_pos(0) = '0' then
                            tx_start <= '1'; tx_is_long <= '1'; current_state <= POINT_LOSE_WAIT;
                        elsif move_tick = '1' then
                            if ball_pos(0) = '1' then
                                tx_start <= '1'; tx_is_long <= '1'; current_state <= POINT_LOSE_WAIT;
                            else
                                ball_pos <= '0' & ball_pos(7 downto 1);
                            end if;
                        end if;
                    end if;

                when WAIT_AWAY =>
                    if btn_evt = '1' then
                        tx_start <= '1'; tx_is_long <= '1'; current_state <= POINT_LOSE_WAIT;
                    elsif rx_pulse_pass = '1' then
                        if is_left = '1' then ball_pos <= "00000001"; else ball_pos <= "10000000"; end if;
                        current_state <= BALL_IN;
                    elsif rx_pulse_lose = '1' then
                        if my_score = 8 then
                            my_score <= 9; tx_start <= '1'; tx_is_long <= '1'; current_state <= GAME_OVER;
                        else
                            my_score <= my_score + 1; current_state <= POINT_WIN_WAIT;
                        end if;
                    end if;

                when POINT_WIN_WAIT =>
                    if btn_evt = '1' then
                        if is_left = '1' then ball_pos <= "10000000"; else ball_pos <= "00000001"; end if;
                        current_state <= BALL_OUT;
                    end if;

                when POINT_LOSE_WAIT =>
                    if rx_pulse_pass = '1' then
                        if is_left = '1' then ball_pos <= "00000001"; else ball_pos <= "10000000"; end if;
                        current_state <= BALL_IN;
                    elsif rx_pulse_lose = '1' then
                        current_state <= GAME_OVER; 
                    end if;
                    
                when GAME_OVER =>
                    null; 

                when others =>
                    current_state <= IDLE;
            end case;

            -- LED 顯示邏輯
            case current_state is
                when IDLE =>
                    led <= "00000000"; 
                when BALL_OUT | BALL_IN =>
                    led <= ball_pos;
                when POINT_WIN_WAIT | POINT_LOSE_WAIT =>
                    led <= "0000" & std_logic_vector(to_unsigned(my_score, 4));
                when GAME_OVER =>
                    if my_score = 9 then led <= "00001001"; else led <= "00000000"; end if;
                when others =>
                    led <= "00000000";
            end case;

        end if;
    end process;

end Behavioral;
