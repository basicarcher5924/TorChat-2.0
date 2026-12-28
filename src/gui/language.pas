{ TorChat - All translatable strings for TorChat GUI i18n

  Copyright (C) 2012 Bernd Kreuss <prof7bit@googlemail.com>

  This source is free software; you can redistribute it and/or modify it under
  the terms of the GNU General Public License as published by the Free
  Software Foundation; either version 3 of the License, or (at your option)
  any later version.

  This code is distributed in the hope that it will be useful, but WITHOUT ANY
  WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS
  FOR A PARTICULAR PURPOSE.  See the GNU General Public License for more
  details.

  A copy of the GNU General Public License is available on the World Wide Web
  at <http://www.gnu.org/copyleft/gpl.html>. You can also obtain it by writing
  to the Free Software Foundation, Inc., 59 Temple Place - Suite 330, Boston,
  MA 02111-1307, USA.
}
unit language;

{$mode objfpc}{$H+}

interface

resourcestring

  //buttons
  BTN_CANCEL = 'Cancel';
  BTN_OK = 'Ok';
  BTN_SAVE_AS = 'Save as...';
  BTN_CLOSE = 'Close';

  //status
  ST_AVAILABLE = 'Available';
  ST_AWAY = 'Away';
  ST_EXTENDED_AWAY = 'Extended away';
  ST_OFFLINE = 'Offline';

  //TaskbarMenu
  MTB_SHOW_HIDE_TORCHAT = 'Show/Hide TorChat';
  MTB_QUIT = 'Quit';

  //popup menu
  MPOP_CHAT = 'Chat...';
  MPOP_SEND_FILE = 'Send file...';
  MPOP_EDIT_CONTACT = 'Edit contact...';
  MPOP_DELETE_CONTACT = 'Delete contact...';
  MPOP_SHOW_OFFLINE_MESSAGES = 'Show queued offline messages';
  MPOP_CLEAR_OFFLINE_MESSAGES = 'Clear queued offline messages';
  MPOP_ACTIVATE_LOG = 'Activate logging to file';
  MPOP_STOP_LOG = 'Stop logging';
  MPOP_DELETE_EXISTING_LOG = 'Delete existing log file';
  MPOP_DELETE_AND_STOP_LOG = 'Delete log and stop logging';
  MPOP_ADD_CONTACT = 'Add contact...';
  MPOP_ABOUT = 'About TorChat 2.0';
  MPOP_COPY_ID = 'Copy my TorChat ID';
  MPOP_MENU = 'Menu';
  MPOP_SETTINGS = 'Settings...';
  MPOP_EDIT_MY_PROFILE = 'Edit my profile...';

  //chat window popup menu
  CPOP_COPY = 'Copy';

  CBTN_SEND = 'Send';

  //confirm delete message box
  D_CONFIRM_DELETE_TITLE = 'Confirm deletion';
  D_CONFIRM_DELETE_MESSAGE = 'Really delete this contact?'#13#10'(%s %s)'#13#10#13#10'Queued messages and the log file of this contact will also be deleted.';

  //warning about log
  D_LOG_WARNING_TITLE = 'TorChat: Logging is active';
  D_LOG_WARNING_MESSAGE = 'Logging to file is activated!'#13#10#13#10'Log File: %s'#13#10#13#10'Remember to delete the log file if you have finished debugging because the log file may contain sensitive information.';

  //warning about used port
  D_WARN_USED_PORT_TITLE = 'TorChat: Port already in use';
  D_WARN_USED_PORT_MESSAGE = 'Something is already listening at %s:%s, nobody will be able to connect to you. Please choose another port in the settings.';

  //warnig about unread messages
  D_WARN_UNREAD_TITLE = 'TorChat: Unread messages';
  D_WARN_UNREAD_MESSAGE = 'There are unread messages.'#13#10'They will be lost forever!'#13#10#13#10'Do you really want to exit TorChat now?';

  //warning about offline buddy
  D_WARN_BUDDY_OFFLINE_TITLE = 'TorChat: Buddy is offline';
  D_WARN_BUDDY_OFFLINE_MESSAGE = 'This operation is not possible with offline buddies';

  //warning about multiple files
  D_WARN_FILE_EMPTY = 'The file ''%s'' is empty or can not be read.';
  D_WARN_FILE_ONLY_ONE_TITLE = 'TorChat: Multiple files';
  D_WARN_FILE_ONLY_ONE_MESSAGE = 'You may not start multiple file transfers with one operation. Start the transfers individually or send a zip-file instead';

  //warning about file save error
  D_WARN_FILE_SAVE_ERROR_TITLE = 'TorChat: Error saving file';
  D_WARN_FILE_SAVE_ERROR_MESSAGE = 'The file ''%s'' could not be created.'#13#10#13#10'%s';

  //warning about file already exists
  D_WARN_FILE_ALREADY_EXISTS_TITLE = 'TorChat: File exists';
  D_WARN_FILE_ALREADY_EXISTS_MESSAGE = 'The file ''%s'' already exists.'#13#10'Overwrite it?';

  //dialog: add/edit contact
  DEC_TITLE_ADD = 'Add new contact';
  DEC_TITLE_EDIT = 'Edit contact';
  DEC_TORCHAT_ID = 'TorChat ID';
  DEC_DISPLAY_NAME = 'Display name';
  DEC_INTRODUCTION = 'Introduction';
  DEC_INTRO_TEXT = 'Hello, this is %s';
  DEC_MSG_LENGTH = 'The address must be 56 characters long, not %d. (The old addresses with 16 characters do not work anymore, the Tor network has switched them off in 2021.)';
  DEC_MSG_ONLY_ALPANUM = 'The address must only contain the letters a-z and the numbers 2-7';
  DEC_MSG_CHECKSUM = 'This address contains a typing error, please copy it again.';
  DEC_MSG_ALREADY_ON_LIST = '%s is already on your list';

  //dialog: edit my profile
  DEP_TITLE = 'Edit my profile';
  DEP_NAME = 'Name';
  DEP_TEXT = 'Text';
  DEP_SET_AVATAR = 'Set Avatar';
  DEP_REMOVE_AVATAR = 'Remove Avatar';
  DEP_AVATAR_SELECT_PNG = 'Select .PNG file to use as your avatar (will be scaled to 64*64, may contain transparency)';
  DEP_PNG_FILES = 'PNG files';
  DEP_ALL_FILES = 'All files';
  DEP_WARN_TITLE = 'Avatar selection not possible';
  DEP_WARN_IS_ALREADY = 'This is already the current avatar';
  DEP_WARN_MUST_BE_PNG = 'The avatar must be a .png file';

  //file transfer window
  DFT_FILE_OPEN_TITLE = 'Send file to %s';
  DFT_FILE_SAVE_TITLE = 'Save file from %s';
  DFT_SEND = 'Sending %s'#13#10'to %s'#13#10'%5.1f%% (%d of %d bytes)';
  DFT_RECEIVE = 'Receiving %s'#13#10'from %s'#13#10'%5.1f%% (%d of %d bytes)';
  DFT_WAITING = 'waiting for connection';
  DFT_STARTING = 'starting transfer';
  DFT_ABORTED = 'transfer aborted';
  DFT_COMPLETE = 'transfer complete';
  DFT_ERROR = 'error';
  DFT_NOT_SAVED = 'The received file has not been saved. Discard it?';

  //settings dialaog
  DSET_TITLE = 'TorChat configuration';
  DSET_NET_TITLE = 'Network';
  DSET_NET_BUILTIN = 'Use the included Tor (recommended)';
  DSET_NET_EXTERNAL = 'Use a Tor that is already running (you must configure the hidden service yourself)';
  DSET_NET_TOR_ADDRESS = 'Tor proxy address';
  DSET_NET_TOR_SOCKS = 'Socks port';
  DSET_NET_OWN_HOSTNAME = 'Own TorChat-ID';
  DSET_NET_LISTEN_INTERFACE = 'Listen interface';
  DSET_NET_LISTEN_PORT = 'Listen port';
  DSET_GUI_TITLE = 'User interface';
  DSET_GUI_LANGUAGE = 'Language';
  DSET_GUI_OPEN_MAIN_HIDDEN = 'Start with minimized main window';
  DSET_GUI_OPEN_CHAT_HIDDEN = 'Stay hidden in the tray when a message arrives';
  DSET_GUI_NOTIFICATION_POPUP = 'Notification pop-up';
  DSET_GUI_LANGUAGE_AUTO = 'Automatic';
  DSET_GUI_FLASH_WINDOW = 'Flash window title on new message';
  DSET_GUI_CLASSIC_MODE = 'Classic mode: contact list only, each chat in its own window';
  DSET_RESTART = 'Some changes will take effect after restarting TorChat.';
  DSET_MISC_TITLE = 'Misc';
  DSET_SEC_TITLE = 'Security';
  DSET_SEC_NOTRACE = 'No-trace mode: keep no logs or temporary files on disk';
  DSET_SEC_NOTRACE_HINT = 'Nothing you write is saved on this computer. Takes effect after restarting.';
  DSET_SEC_PASS_INTRO = 'Protect this profile (your identity, contacts and history) with a passphrase. It is encrypted while TorChat is closed and asked for when it opens.';
  DSET_SEC_PASS_STATUS_ON = 'This profile is protected with a passphrase.';
  DSET_SEC_PASS_STATUS_OFF = 'This profile is not protected.';
  DSET_SEC_PASS_OFF = 'Protect with a passphrase...';
  DSET_SEC_PASS_ON = 'Remove passphrase...';
  DSET_SEC_PASS_NEW = 'New passphrase (at least 8 characters)';
  DSET_SEC_PASS_REPEAT = 'Repeat the passphrase';
  DSET_SEC_PASS_MISMATCH = 'The two passphrases do not match.';
  DSET_SEC_PASS_SHORT = 'Please use at least 8 characters.';
  DSET_SEC_PASS_WARN = 'Important: if you forget this passphrase, your identity and messages cannot be recovered. There is no way to reset it.';
  DSET_SEC_PASS_SET = 'Passphrase set. The profile will be encrypted when you close TorChat.';
  DSET_SEC_PASS_REMOVE_Q = 'Remove the passphrase? The profile will no longer be encrypted on this computer.';
  DSET_SEC_PASS_REMOVED = 'Passphrase removed.';
  DSET_SEC_WIPE = 'Delete this profile from this computer...';
  DSET_SEC_WIPE_INTRO = 'Panic button: securely erase this identity, contacts and history from this computer and close TorChat at once.';
  DSET_SEC_WIPE_Q = 'This permanently erases your identity, your contacts and every message from THIS computer, and closes TorChat. It cannot be undone. Continue?';
  DSET_UNLOCK_TITLE = 'Unlock profile';
  DSET_UNLOCK_PROMPT = 'Enter the passphrase for this profile to unlock it.';
  DSET_UNLOCK_WRONG = 'Wrong passphrase.';
  DSET_MISC_TEMP_IN_DATA = 'Store temporary files inside data directory';
  DSET_MISC_TEMP_CUSTOM_DIR = 'Temporary directory (leave empty for OS-default)';

  //notices in the chat window (those in square brackets)
  NOTICE_DELAYED_MSG_WAITING = 'delayed messages waiting to be sent';
  NOTICE_DELAYED_MSG_SENT = 'delayed messages have been sent';
  NOTICE_DELAYED = 'delayed';

  //discreet delivery status shown next to our own messages
  ST_MSG_SENT = 'sent';
  ST_MSG_SEEN = 'seen';

  DATE_TODAY = 'Today';
  DATE_YESTERDAY = 'Yesterday';

  //messagebox for offline messages
  MSG_OFFLINE_TITLE = 'TorChat: queued messages';
  MSG_OFFLINE_EMPTY = 'there are no (more) queued messages for %s';
  MSG_OFFLINE_QUEUED = 'queued offline messages for %s:'#13#10#13#10'%s';

  //buddy list mouse hover popup
  BPOP_BUDDY_IS_OFFLINE = 'Buddy is offline';
  BPOP_CONNECTED_AWAITING_RETURN_CONN = 'Connected, awaiting return connection...';
  BPOP_CLIENT_SOFTWARE = 'Client: %s %s';

  //logging of conversations to file
  LOG_HEADER = 'This log file is not signed and has no cogency of proof';
  LOG_STARTED = 'Logging started';
  LOG_STOPPED = 'Logging stopped';
  LOG_DELETED = 'Log files have been deleted';
  LOG_IS_ACTIVATED = 'Logging to file is activated:'#13#10'%s';
  LOG_IS_STOPPED_OLD_LOG_FOUND = 'Logging is stopped but old log file still exists:'#13#10'%s';

  //status line
  TOR_STARTING = 'Connecting to Tor... %d%%';
  TOR_READY = 'Connected to the Tor network';
  TOR_OFFLINE = 'Offline';
  TOR_MISSING = 'tor.exe not found!';
  ID_COPIED = 'Your TorChat ID is in the clipboard';
  POPUP_ONLINE = '%s is online';
  POPUP_FILE = '%s is sending you a file: %s';
  CHAT_FILE_IN = 'incoming file: %s';
  MYSELF = 'Me';

  BTN_YES = 'Yes';
  BTN_NO = 'No';
  UI_WELCOME = 'Select a contact to start chatting, or add a new one with its TorChat ID.';
  UI_YOUR_ID = 'Your TorChat ID';
  UI_STARTING_ID = 'Your ID is being created...';
  UI_COPY_ID = 'Copy my ID';
  UI_ADD_CONTACT = 'Add contact';
  UI_ME = 'Me';
  CPOP_COPY_ALL = 'Copy whole conversation';
  SD_BUTTON = 'Self-destruct';
  SD_NOW = 'Destroy this conversation now...';
  SD_CONTACT_MENU = 'Self-destruct conversation...';
  SD_ALL_MENU = 'Self-destruct all conversations...';
  SD_TIMER_TITLE = 'Messages disappear after:';
  SD_TIMER_OFF = 'Never';
  SD_TIMER_30S = '30 seconds';
  SD_TIMER_5M = '5 minutes';
  SD_TIMER_1H = '1 hour';
  SD_TIMER_1D = '1 day';
  SD_TIMER_OTHER = '%d seconds';
  SD_CONFIRM_TITLE = 'Self-destruct';
  SD_CONFIRM = 'Destroy the conversation with %s?'#13#10#13#10'Messages, queued messages and the log file will be deleted here and, if their TorChat allows it, also on the computer of your contact. Files that have already been saved are not deleted. This can not be undone.';
  SD_CONFIRM_ALL = 'Destroy ALL conversations?'#13#10#13#10'Messages, queued messages and log files of all contacts will be deleted here and, if their TorChat allows it, also on the computers of your contacts. Files that have already been saved are not deleted. This can not be undone.';
  SD_CONFIRM_BUTTON = 'Destroy';
  SD_DONE_LOCAL = 'Conversation destroyed on this computer';
  SD_WAITING = 'It will be destroyed on the other side as soon as your contact is online';
  SD_DONE_REMOTE = 'Also destroyed on the other side';
  SD_REFUSED = 'Your contact does not allow to destroy the conversation on their computer';
  SD_UNSUPPORTED = 'Your contact has an older version without self-destruction, their copy still exists';
  SD_BY_BUDDY = '%s has destroyed this conversation';
  SD_TIMER_SET = 'Messages now disappear after: %s';
  SD_TIMER_SET_BUDDY = '%s has changed it, messages now disappear after: %s';
  SD_TIMER_REFUSED = 'Your contact does not allow disappearing messages, they only disappear here';
  SD_TIMER_UNSUPPORTED = 'Your contact has an older version, messages only disappear on this computer';
  SD_ALLOW = 'Contacts may destroy our conversation on this computer, including the log';
  DSET_GUI_THEME = 'Appearance';
  DSET_GUI_THEME_AUTO = 'Same as Windows';
  DSET_GUI_THEME_LIGHT = 'Light';
  DSET_GUI_THEME_DARK = 'Dark';

  //about box
  ABOUT_TITLE = 'About TorChat 2.0';
  ABOUT_TEXT = 'Anonymous serverless instant messenger. Every client is a Tor onion service, the messages go directly from one to the other through the Tor network.'#13#10#13#10'Copyright (C) 2026 Basicarcher'#13#10'Based on TorChat (C) 2012 Bernd Kreuss. Onion addresses v3.'#13#10#13#10'Free software, GNU General Public License version 3 or later. TorChat is produced independently from the Tor(R) anonymity software and is not related with or sponsored by torproject.org.';


implementation

end.

