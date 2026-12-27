// Applied migrations use this, so what it returns must never change.
// SQLite's default trim only removes ASCII spaces. Match Dart String.trim.
const sqlWhitespace =
    'char(9,10,11,12,13,32,133,160,5760,8192,8193,8194,8195,8196,8197,8198,8199,8200,8201,8202,8232,8233,8239,8287,12288,65279)';

String boundedTextCheck(String column, int maximum, {bool blank = false}) =>
    'instr($column, char(0)) = 0 AND length($column) <= $maximum'
    '${blank ? '' : ' AND length(trim($column, $sqlWhitespace)) > 0'}';
