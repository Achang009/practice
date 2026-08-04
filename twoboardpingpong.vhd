library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.STD_LOGIC_UNSIGNED.ALL;

-- ============================================================
--  ping_pong_dual_16led (跨板 16 LED 版本 - Master/Slave 命名版)
-- ============================================================
entity ping_pong_dual is
    Port ( 
        i_clk       : in    STD_LOGIC;                     -- 本板板載時脈
        i_rst       : in    STD_LOGIC;                     -- 本板重置鍵
        i_is_master : in    STD_LOGIC;                     -- 開關: '1'=主板, '0'=從板
        i_btn_local : in    STD_LOGIC;                     -- 本板按鍵(發球/擊球鍵)

        led_bus     : inout STD_LOGIC_VECTOR(7 downto 0);  -- 杜邦線: 從板顯示的球位置 / 分數
        clk_bus     : inout STD_LOGIC;                     -- 杜邦線: 同步時脈
        btn_bus     : inout STD_LOGIC;                     -- 杜邦線: 按鍵訊號

        o_led       : out   STD_LOGIC_VECTOR(7 downto 0)   -- 本板LED(主板顯示的球位置 / 分數)
    );
end ping_pong_dual;

architecture Behavioral of ping_pong_dual is
    
    type t_state is (wait_serve, serve_M, serve_S, play, check_win, win_S, win_M); 
    constant bits : integer := 25; 

    signal state      : t_state;
    -- 將原本 8-bit LED 擴充為兩段 (主板與從板)
    signal led_m      : STD_LOGIC_VECTOR(7 downto 0);  -- 主板的 LED 狀態 (左半場)
    signal led_s      : STD_LOGIC_VECTOR(7 downto 0);  -- 從板的 LED 狀態 (右半場)
    signal dir        : STD_LOGIC; 
    signal sc_M       : STD_LOGIC_VECTOR(3 downto 0);  -- 主板分數
    signal sc_S       : STD_LOGIC_VECTOR(3 downto 0);  -- 從板分數
    signal cnt        : STD_LOGIC_VECTOR(bits-1 downto 0) := (others => '0');
    signal f_clk      : std_logic;

    signal btnM_reg, btnS_reg       : std_logic;
    signal btnM_pulse, btnS_pulse   : std_logic;

    signal led_reg    : STD_LOGIC_VECTOR(7 downto 0);  -- 從板用來接收顯示的暫存器

begin

    -- ========================================================
    -- 板間通訊線驅動
    -- 主板驅動 led_s 給從板顯示，從板收到後放進 led_reg
    -- ========================================================
    led_bus <= led_s      when i_is_master = '1' else (others => 'Z');
    clk_bus <= f_clk      when i_is_master = '1' else 'Z';
    btn_bus <= i_btn_local when i_is_master = '0' else 'Z';
    
    o_led <= led_m when i_is_master = '1' else led_reg;

    -- 1.除頻器
    frequencydivider: process(i_clk, i_rst)
    begin
        if i_rst = '1' then cnt <= (others => '0');
        elsif rising_edge(i_clk) then cnt <= cnt + 1;
        end if;
    end process;
    f_clk <= cnt(bits-1);

    -- 2. 按鍵暫存器 (M 代表主板按鍵, S 代表從板傳來的按鍵)
    p_btn: process(f_clk, i_rst)
    begin
        if i_rst = '1' then
            btnM_reg <= '0';
            btnS_reg <= '0';
        elsif rising_edge(f_clk) then
            btnM_reg <= i_btn_local;
            btnS_reg <= btn_bus;
        end if;
    end process;
    btnM_pulse <= '1' when (i_btn_local = '1' and btnM_reg = '0') else '0';
    btnS_pulse <= '1' when (btn_bus = '1' and btnS_reg = '0') else '0';

    -- 3. 主狀態機
    FSM: process(f_clk, i_rst)
    begin
        if i_rst = '1' then
            state <= wait_serve;
        elsif rising_edge(f_clk) then
            case state is
                when wait_serve =>
                    if btnM_pulse = '1' then    state <= serve_M; 
                    elsif btnS_pulse = '1' then state <= serve_S; 
                    end if;
                when serve_M | serve_S =>
                    state <= play;
                when play =>    
                    -- 主板漏接或提前擊球 -> check_win
                    if (dir = '1' and led_m(7) = '1' and btnM_pulse = '0') or (led_m(7) = '0' and btnM_pulse = '1') then
                        state <= check_win;
                    -- 從板漏接或提前擊球 -> check_win
                    elsif (dir = '0' and led_s(0) = '1' and btnS_pulse = '0') or (led_s(0) = '0' and btnS_pulse = '1') then
                        state <= check_win;
                    end if;
                when check_win =>
                    if sc_M = "1001" then    state <= win_M;  -- 主板 9 分獲勝
                    elsif sc_S = "1001" then state <= win_S;  -- 從板 9 分獲勝
                    else                     state <= wait_serve; 
                    end if;
                when win_M | win_S =>
                    state <= state; 
                when others =>  
                    state <= wait_serve;
            end case;
        end if;
    end process;

    -- 4. 16-bit LED 位置控制 (跨板移位)
    p_led: process(f_clk, i_rst)
    begin
        if i_rst = '1' then 
            led_m <= "00000000";
            led_s <= "00000000";
        elsif rising_edge(f_clk) then
            case state is
                when wait_serve | check_win | win_M | win_S => 
                    -- 顯示分數時，主板與從板各顯示 4-bit 的主板與從板分數
                    led_m <= sc_M & sc_S;
                    led_s <= sc_M & sc_S; 
                when serve_M =>
                    -- 主板發球：球出現在主板最左側
                    led_m <= "10000000"; 
                    led_s <= "00000000";
                when serve_S =>
                    -- 從板發球：球出現在從板最右側
                    led_m <= "00000000"; 
                    led_s <= "00000001";
                when play =>
                    -- 主板成功擊打回擊
                    if led_m(7) = '1' and btnM_pulse = '1' then      
                        led_m <= "01000000";
                        led_s <= "00000000";
                    -- 從板成功擊打回擊
                    elsif led_s(0) = '1' and btnS_pulse = '1' then   
                        led_m <= "00000000";
                        led_s <= "00000010";
                    else
                        if dir = '0' then 
                            -- 球往右移動 (主板 -> 從板)
                            led_s <= led_m(0) & led_s(7 downto 1); 
                            led_m <= '0' & led_m(7 downto 1);
                        else              
                            -- 球往左移動 (從板 -> 主板)
                            led_m <= led_m(6 downto 0) & led_s(7); 
                            led_s <= led_s(6 downto 0) & '0';
                        end if;
                    end if;
                when others => 
                    led_m <= (others => '0');
                    led_s <= (others => '0');
            end case;
        end if;
    end process;

    -- 5. 球的移動方向控制
    p_dir: process(f_clk, i_rst)
    begin
        if i_rst = '1' then dir <= '0';
        elsif rising_edge(f_clk) then
            if state = serve_M then 
                dir <= '0';
            elsif state = serve_S then 
                dir <= '1';
            elsif state = play then
                if led_m(7) = '1' and btnM_pulse = '1' then      dir <= '0'; 
                elsif led_s(0) = '1' and btnS_pulse = '1' then   dir <= '1'; 
                end if;
            end if;
        end if;
    end process;

    -- 6. 計分控制
    p_score: process(f_clk, i_rst)
    begin
        if i_rst = '1' then 
            sc_M <= "0000";
            sc_S <= "0000";
        elsif rising_edge(f_clk) then
            if state = play then
                -- 主板漏接或提前擊球 -> 從板得分
                if (dir = '1' and led_m(7) = '1' and btnM_pulse = '0') or (led_m(7) = '0' and btnM_pulse = '1') then
                    sc_S <= sc_S + 1;
                -- 從板漏接或提前擊球 -> 主板得分
                elsif (dir = '0' and led_s(0) = '1' and btnS_pulse = '0') or (led_s(0) = '0' and btnS_pulse = '1') then
                    sc_M <= sc_M + 1;
                end if;
            end if;
        end if;
    end process;

    -- 7. 從板接收暫存器
    p_display: process(clk_bus)
    begin
        if rising_edge(clk_bus) then
            led_reg <= led_bus;
        end if;
    end process;

end Behavioral;
