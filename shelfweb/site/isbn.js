function checkDigit(prefix) {
  let sum = 0
  for (let i = 0; i < 12; i++) sum += Number(prefix[i]) * (i % 2 ? 3 : 1)
  return (10 - sum % 10) % 10
}

// Keep the catalog value intact. Compare equivalent valid 10/13 digit editions.
export function isbn13(value) {
  if (!value) return ''
  const digits = value
    .replace(/[０-９Ｘｘ]/gu, c => String.fromCharCode(c.charCodeAt(0)-0xfee0))
    .replace(/[\s‐-―−ー－-]/gu,'').toUpperCase()
  if (/^97[89]\d{10}$/.test(digits)) {
    return checkDigit(digits) === Number(digits[12]) ? digits : ''
  }
  if (!/^\d{9}[\dX]$/.test(digits)) return ''
  let sum = 0
  for (let i = 0; i < 10; i++) {
    sum += (digits[i] === 'X' ? 10 : Number(digits[i])) * (10-i)
  }
  if (sum % 11) return ''
  const prefix = '978' + digits.slice(0,9)
  return prefix + checkDigit(prefix)
}
