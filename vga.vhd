library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity vga_controller is
    Port ( 
        i_clk     : in  STD_LOGIC;                      -- 系統時鐘輸入
        i_rst     : in  STD_LOGIC;                      -- 非同步重置輸入 (高電位觸發)
        o_hsync   : out STD_LOGIC;                      -- 水平同步訊號
        o_vsync   : out STD_LOGIC;                      -- 垂直同步訊號
        o_red     : out STD_LOGIC_VECTOR (3 downto 0);  -- 紅色訊號
        o_green   : out STD_LOGIC_VECTOR (3 downto 0);  -- 綠色訊號
        o_blue    : out STD_LOGIC_VECTOR (3 downto 0)   -- 藍色訊號
    );
end vga_controller;

architecture Behavioral of vga_controller is
    constant h_display : integer := 640;  -- 顯示區域
    constant h_fp      : integer := 16;   -- 前肩
    constant h_sync    : integer := 96;   -- 同步訊號
    constant h_bp      : integer := 48;   -- 後肩
    constant h_total   : integer := h_display + h_fp + h_sync + h_bp;
    constant v_display : integer := 480;  -- 顯示區域
    constant v_fp      : integer := 10;   -- 前肩
    constant v_sync    : integer := 2;    -- 同步訊號
    constant v_bp      : integer := 33;   -- 後肩
    constant v_total   : integer := v_display + v_fp + v_sync + v_bp;
    signal f_clk  : std_logic := '0';
    signal h_cnt    : integer range 0 to h_total - 1 := 0;
    signal v_cnt    : integer range 0 to v_total - 1 := 0;

begin

    process(i_clk, i_rst)
    begin
        if i_rst = '1' then
            f_clk <= '0';
        elsif rising_edge(i_clk) then
            f_clk <= not f_clk;
        end if;
    end process;

    -- [水平計數器] 只負責控制 h_cnt
    process(f_clk, i_rst)
    begin
        if i_rst = '1' then
            h_cnt <= 0;
        elsif rising_edge(f_clk) then
            if h_cnt = h_total - 1 then
                h_cnt <= 0;
            else
                h_cnt <= h_cnt + 1;
            end if;
        end if;
    end process;

    -- [垂直計數器] 只負責控制 v_cnt
    process(f_clk, i_rst)
    begin
        if i_rst = '1' then
            v_cnt <= 0;
        elsif rising_edge(f_clk) then
            if h_cnt = h_total - 1 then
                if v_cnt = v_total - 1 then
                    v_cnt <= 0;
                else
                    v_cnt <= v_cnt + 1;
                end if;
            end if;
        end if;
    end process;

    -- [水平同步訊號] 控制 o_hsync
    process(f_clk, i_rst)
    begin
        if i_rst = '1' then
            o_hsync <= '1';  -- 同步訊號預設為高電位
        elsif rising_edge(f_clk) then
            -- 當計數器進入「同步訊號」區間時拉低電位 (Active Low)
            if (h_cnt >= h_display + h_fp) and 
               (h_cnt < h_display + h_fp + h_sync) then
                o_hsync <= '0';
            else
                o_hsync <= '1';
            end if;
        end if;
    end process;

    -- [垂直同步訊號] 控制 o_vsync
    process(f_clk, i_rst)
    begin
        if i_rst = '1' then
            o_vsync <= '1';  -- 同步訊號預設為高電位
        elsif rising_edge(f_clk) then
            -- 當計數器進入「同步訊號」區間時拉低電位 (Active Low)
            if (v_cnt >= v_display + v_fp) and 
               (v_cnt < v_display + v_fp + v_sync) then
                o_vsync <= '0';
            else
                o_vsync <= '1';
            end if;
        end if;
    end process;

    -- [畫面繪製 - 紅色通道] 控制 o_red
    process(f_clk, i_rst)
    begin
        if i_rst = '1' then
            o_red <= "0000";
        elsif rising_edge(f_clk) then
            if (h_cnt < h_display and v_cnt < v_display) then
                if (h_cnt < 200 and v_cnt < 200) then
                    o_red <= "1111"; 
                else
                    o_red <= "0000";
                end if;
            else
                o_red <= "0000";
            end if;
        end if;
    end process;
    
    process(f_clk, i_rst)
    begin
        if i_rst = '1' then
            o_green <= "0000";
        elsif rising_edge(f_clk) then
            -- 範例未使用綠色
            o_green <= "0000";
        end if;
    end process;

    process(f_clk, i_rst)
    begin
        if i_rst = '1' then
            o_blue <= "0000";
        elsif rising_edge(f_clk) then
            if (h_cnt < h_display and v_cnt < v_display) then
                -- 除了紅區塊外，其餘背景塗藍
                if (h_cnt < 200 and v_cnt < 200) then
                    o_blue <= "0000";
                else
                    o_blue <= "1111";
                end if;
            else
                o_blue <= "0000"; -- 離開可視區強制歸零
            end if;
        end if;
    end process;

end Behavioral;
