# Frontend Patterns

## Server Component data fetching (Next.js 15)

When to use: any page that doesn't need client interactivity.

```tsx
// app/dashboard/page.tsx
export default async function DashboardPage() {
  const data = await db.query.users.findMany()
  return <UserTable data={data} />
}
```

Rule: default to Server Components. Only add "use client" when you need hooks or events.

#nextjs #server-components #data-fetching

## Form pattern (React Hook Form + Zod)

When to use: any form with validation.

```tsx
const schema = z.object({
  email: z.string().email(),
  name: z.string().min(2),
})

type FormData = z.infer<typeof schema>

export function SignupForm() {
  const form = useForm<FormData>({
    resolver: zodResolver(schema),
  })

  return (
    <Form {...form}>
      <FormField name="email" render={({ field }) => (
        <FormItem>
          <FormLabel>Email</FormLabel>
          <FormControl><Input {...field} /></FormControl>
          <FormMessage />
        </FormItem>
      )} />
    </Form>
  )
}
```

Rule: Zod schema is the source of truth. Infer TypeScript types from it, never duplicate.

#forms #zod #react-hook-form

## Conditional classes with cn()

```tsx
import { cn } from "@/lib/utils"

<div className={cn(
  "rounded-lg border p-4",
  isActive && "border-blue-500 bg-blue-50",
  isDisabled && "opacity-50 pointer-events-none"
)} />
```

Rule: never string concatenation for classes. Always cn() from shadcn/ui utils.

#tailwind #shadcn #styling
