library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use ieee.numeric_std.all;
use Std.TextIO.all;
use work.cputypes.all;
use work.types_pkg.all;

-- Uncomment the following library declaration if using
-- arithmetic functions with Signed or Unsigned values
--use IEEE.NUMERIC_STD.ALL;

-- Uncomment the following library declaration if instantiating
-- any Xilinx primitives in this code.
library UNISIM;
use UNISIM.VComponents.all;

entity r3_expansion is
  Port ( cpuclock : STD_LOGIC;         
         clock27 : std_logic;
         clock81 : std_logic;
         clock270 : std_logic;

         -- PMOD connectors on the MEGA65 main board
         -- We say R3 onwards, but in theory we can work with the R2 board
         -- as well, but that has a smaller FPGA, and no cut-outs in the
         -- case for the extra ports.
         p1lo : inout std_logic_vector(3 downto 0);
         p1hi : inout std_logic_vector(3 downto 0);
         p2lo : inout std_logic_vector(3 downto 0);
         p2hi : inout std_logic_vector(3 downto 0);

         -- C1565 port XXX

         -- USER port XXX
         fastio_addr : in unsigned(19 downto 0);
         fastio_write : in std_logic;
         fastio_read : in std_logic;
         fastio_wdata : in unsigned(7 downto 0);
         fastio_rdata : out unsigned(7 downto 0);

         -- TAPE port XXX

         -- Video and Audio feed for composite video port
         chroma : in unsigned(7 downto 0);
         luma : in unsigned(7 downto 0);
         composite : in unsigned(7 downto 0);
         audio : in unsigned(7 downto 0)
         
         );

end r3_expansion;

architecture gothic of r3_expansion is

  constant seq_0 : unsigned(7 downto 0) := "00000000";
  constant seq_1 : unsigned(7 downto 0) := "10000000";
  constant seq_2 : unsigned(7 downto 0) := "10001000";
  constant seq_3 : unsigned(7 downto 0) := "00100101";
  constant seq_4 : unsigned(7 downto 0) := "01010101";
  constant seq_5 : unsigned(7 downto 0) := "01011011";
  constant seq_6 : unsigned(7 downto 0) := "01110111";
  constant seq_7 : unsigned(7 downto 0) := "01111111";
  constant seq_8 : unsigned(7 downto 0) := "11111111";

  signal chroma_high : unsigned(5 downto 3) := (others => '0');
  signal luma_high : unsigned(5 downto 3) := (others => '0');
  signal chroma_low : unsigned(7 downto 0) := (others => '0');
  signal luma_low : unsigned(7 downto 0) := (others => '0');

  signal sub_clock : integer range 0 to 7 := 0;

  -- expansion board --
  -- signal wifi_en : std_logic = '0';
    -- PMOD1 pin1 B35_L5_N => p1lo[0]
    -- PMOD1 pin3 B35_L3_N => p1lo[1]
    -- PMOD1 pin5 B35_L2_N => p1lo[2]
    -- PMOD1 pin7 B35_L1_N => p1lo[3]

  subtype unsigned2_0_t is unsigned(2 downto 0);
  subtype unsigned7_0_t is unsigned(7 downto 0);
  
  function pick_sub_clock(n : unsigned2_0_t) return unsigned7_0_t is
  begin
    case n is
      when "000" => return seq_1;
      when "001" => return seq_2;
      when "010" => return seq_3;
      when "011" => return seq_4;
      when "100" => return seq_5;
      when "101" => return seq_6;
      when "110" => return seq_7;
      when "111" => return seq_8;
      when others => return seq_0;
    end case;
  end pick_sub_clock;    
  
begin

  process (clock270,clock81,clock27,cpuclock,fastio_addr,fastio_wdata,fastio_read,fastio_write) is
  variable stateMachine : integer := 0;
  variable eb0bus_index  : integer := 32; -- current index of RDATA / WDATA
  variable eb0bus_wdata  : unsigned(31 downto 0); -- EXP_WDATA to expansion board
  variable eb0bus_rdata  : unsigned(31 downto 0); -- EXP_RDATA from expansion board
  variable eb0bus_clockdivider : integer := 100; -- bus divider - just for my fun and learing
  variable temp          : std_ulogic;
  begin
    if rising_edge(clock27) then
      -- Toggle bottom bit of DAC really fast to simulate higher
      -- resolution than the 4 bits we have.
      -- With appropriate filtering of the resulting signal,
      -- this should gain us 2 extra bits of resolution
      chroma_high <= chroma(7 downto 5); 
      chroma_low <= pick_sub_clock(chroma(4 downto 2));
      luma_high <= luma(7 downto 5);
      luma_low <= pick_sub_clock(luma(4 downto 2));
    end if;
    
    if rising_edge(clock270) then
      -- Bit order on PMODs is reversed
      for i in 0 to 2 loop
        p2lo(i) <= chroma_high(5-i);
        p2hi(i) <= luma_high(5-i);
      end loop;
      -- We want at least 8 bits of total resolution,
      -- so we do PWM on lowest bit (and later on all
      -- bits, with 4x or 8x step between resistors, instead
      -- of just 2x).
      p2lo(3) <= chroma_low(sub_clock);
      p2hi(3) <= luma_low(sub_clock);
      if sub_clock /= 7 then
        sub_clock <= sub_clock + 1;
      else
        sub_clock <= 0;
      end if;
      
    end if;


    -- Register reading is asynchronous to avoid wait states
    if fastio_read='1' then
      if true then
        -- Use this notation to create entries for auto-populating iomap.txt
        -- @IO:GS $D0E7 "Accessory enable signal" - power on WiFi module
        -- @IO:GS $D0E7.0 "Accessory enable signal" - power on WiFi module
        case fastio_addr(19 downto 0) is
          when x"D00E7" | x"D10E7" | x"D20E7" | x"D30E7" =>
            -- @IO:GS $D0E7.0 "Accessory enable signal" - power on WiFi module
            fastio_rdata(0) <= eb0bus_wdata(17);
            fastio_rdata(1) <= '0';
            fastio_rdata(2) <= '0';
            fastio_rdata(3) <= '0';
            fastio_rdata(4) <= '0';
            fastio_rdata(5) <= '0';
            fastio_rdata(6) <= '0';
            fastio_rdata(7) <= '0';
          when others => fastio_rdata <= (others => 'Z');
        end case;

      else
        fastio_rdata <= (others => 'Z');
      end if;
    else
      fastio_rdata <= (others => 'Z');
    end if;



    if rising_edge(cpuclock) then
      if fastio_write='1' then
        case fastio_addr(19 downto 0) is
          when x"D00E7" | x"D10E7" | x"D20E7" | x"D30E7" =>
            report "Accessory enable: enabling WiFi";
            temp := fastio_wdata(0);
            eb0bus_wdata(17) := temp;
          when others =>
            null;
        end case;
      end if;

      -- try to drive wifi_en --
      -- signal eb0bus_exp_latch : std_logic = '0'; -- PMOD1 pin1 B35_L5_N => p1lo[0]
      -- signal eb0bus_exp_clock : std_logic = '0'; -- PMOD1 pin3 B35_L3_N => p1lo[1]
      -- signal eb0bus_exp_wdata : std_logic = '0'; -- PMOD1 pin5 B35_L2_N => p1lo[2]
      -- signal eb0bus_exp_rdata : std_logic = '0'; -- PMOD1 pin7 B35_L1_N => p1lo[3]
--      eb0bus_wdata(0) <= '1';
--      eb0bus_wdata(31) := '1';
--      eb0bus_wdata(0) <= '1';
--      eb0bus_wdata(17) <= '1';
      eb0bus_clockdivider := eb0bus_clockdivider -1;
      if eb0bus_clockdivider <= 0 then
        eb0bus_clockdivider := 10000;
        case stateMachine is
          when 0 =>
            eb0bus_index := 32;
            -- rising edge will write data! --
            -- eb0bus_exp_clock <= '0';
            p1lo(1) <= '0';
            stateMachine := stateMachine +10;
          when 10 => -- shift current value through --
            -- on getting low prepare signals, so rising edge will have signals set --
            eb0bus_index := eb0bus_index -1;
            -- eb0bus_exp_wdata <= eb0bus_wdata(eb0bus_index);
            p1lo(2) <= eb0bus_wdata(eb0bus_index);
            --eb0bus_exp_rdata <= p1lo(3);
            -- eb0bus_rdata(eb0bus_index) <= eb0bus_exp_rdata;
            stateMachine := stateMachine +10;
          when 20 => -- increase by clock high --
            -- eb0bus_exp_clock <= '1';
            p1lo(1) <= '1';
            stateMachine := stateMachine +10;
          when 30 => -- reset clock to low --
            -- eb0bus_exp_clock <= '0';
            p1lo(1) <= '0';
            -- are we done yet? --
            if eb0bus_index <= 0 then
              stateMachine := stateMachine +10;
            else -- no, we jump back into pushing / reading next value --
              stateMachine := 10;
            end if;


            when 40 => -- we are done pushing data, so latch it --
            --eb0bus_exp_latch <= '1';
            p1lo(0) <= '1';
            p1lo(2) <= '0'; -- just clean up --
            stateMachine := stateMachine +10;
          when 50 => -- one more cycle, maybe for sure then? --
            -- eb0bus_exp_latch <= '1';
            p1lo(0) <= '1';
            stateMachine := stateMachine +10;
          when 60 => -- we are done, jump back to start --
            -- eb0bus_exp_latch <= '0';
            p1lo(0) <= '0';
            stateMachine := 0;
          when others =>
            stateMachine := 0;
        end case;
      end if;
      -- lets drive the eb0bus with new data...
--      p1lo(0) <= eb0bus_exp_latch;
--      p1lo(1) <= eb0bus_exp_clock;
--      p1lo(2) <= eb0bus_exp_wdata;
      -- eb0bus: that is it --
    end if;

  end process;
  
end gothic;

