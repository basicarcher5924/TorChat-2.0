unit tc_const;

{$mode objfpc}{$H+}

interface

const
  SOFTWARE_NAME : String = 'TorChat';
  SOFTWARE_VERSION : String = '2.0';

  SECONDS_SEND_KEEPLIVE = 120;   // don't change, protocol specification
  SECONDS_WAIT_KEEPALIVE = 240;  // don't change, protocol specification

  SECONDS_WAIT_FOR_PONG = 240;   // incoming conn timeout, should be 240
  SECONDS_KEEP_ON_TEMPLIST = 240;
  SECONDS_INITIAL_RECONNECT = 10;
  SECONDS_STUCK_CONNECT = 20;    // retry when they are online but we don't get through
  SECONDS_FIRST_CONNECT = 5;     // first connect after TBuddy.Create

  FILE_TRANSFER_BLOCK_SIZE = 8192;
  FILE_TRANSFER_BLOCKS_WAIT = 8;
  FILE_TRANSFER_SECONDS_WAIT = 120;

  MAX_LINE_LENGTH = 512 * 1024;  // longest accepted protocol message
  MAX_ANON_CONNECTIONS = 64;     // not yet authenticated connections
  MAX_TEMP_BUDDIES = 32;         // unknown people trying to talk to us

implementation

end.

